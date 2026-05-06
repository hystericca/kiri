const std = @import("std");
const ansi = @import("ansi.zig");
const prompt = @import("prompt.zig");
const theme_mod = @import("theme.zig");

pub const MessageStyleId = theme_mod.MessageStyleId;
pub const SymbolId = theme_mod.SymbolId;

pub const InitError = error{
    InvalidTheme,
};

pub const RenderError = error{
    FlushFailed,
    NoSpaceLeft,
    WriteFailed,
};

pub const ConfirmError = RenderError || prompt.Error || error{
    Cancelled,
};

pub const TextError = RenderError || prompt.ReadLineError;

pub const Error = InitError || ConfirmError || TextError;

/// Kiri doesn't allocate to the heap so if any cap
/// is too small rendering or input returns `error.NoSpaceLeft`
pub const Caps = struct {
    max_logs: usize = 8,
    max_log_bytes: usize = 512,
    max_message_bytes: usize = 1024,
    max_input_bytes: usize = 512,
    max_render_bytes: usize = 8192,

    pub fn validate(comptime self: Caps) void {
        if (self.max_logs == 0) @compileError("Kiri needs at least one log slot");
        if (self.max_logs > std.math.maxInt(u8)) @compileError("log indices are u8 storage");
        if (self.max_log_bytes > std.math.maxInt(u16)) @compileError("log lengths are u16 storage");
        if (self.max_message_bytes > std.math.maxInt(u16)) @compileError("message byte offsets are u16 storage");
        if (self.max_input_bytes > std.math.maxInt(u16)) @compileError("input lengths are u16 storage");
    }
};

pub const default_caps: Caps = .{};

pub const PromptChoice = enum(u8) {
    no,
    yes,

    fn fromBool(value: bool) PromptChoice {
        return if (value) .yes else .no;
    }

    fn toBool(choice: PromptChoice) bool {
        return choice == .yes;
    }

    fn toggled(choice: PromptChoice) PromptChoice {
        return switch (choice) {
            .no => .yes,
            .yes => .no,
        };
    }
};

pub const MessageView = struct {
    text: []const u8,
    style: MessageStyleId = theme_mod.default_message_style,
};

pub const StatusView = struct {
    prefix: []const u8 = "",
    text: []const u8,
};

pub const ScreenUpdate = struct {
    message: ?MessageView = null,
    status: ?StatusView = null,
};

pub const TextPrompt = struct {
    message: []const u8,
    placeholder: []const u8 = "",
};

pub const ClearMode = enum(u8) {
    preserve,
    screen,
};

pub const ScreenOptions = struct {
    /// borrowed theme data
    theme: ?*const theme_mod.Theme = null,
    input_fd: std.posix.fd_t = std.posix.STDIN_FILENO,
    clear_mode: ClearMode = .preserve,
    color_mode: ansi.ColorMode = .escape_codes,
};

const ScreenMode = enum(u8) {
    normal,
    status,
    confirm,
};

const RawModeState = enum(u8) {
    active,
    restored,
};

const ConfirmAction = enum(u8) {
    toggle,
    yes,
    no,
    accept,
    cancel,
    other,
};

const style_bold: theme_mod.Style = .{ .codes = &.{.bold} };
const style_dim: theme_mod.Style = .{ .codes = &.{.dim} };
const style_confirm_active: theme_mod.Style = .{ .codes = &.{ .bg_green, .black } };

pub fn Storage(comptime caps: Caps) type {
    caps.validate();
    return struct {
        log_lens: [caps.max_logs]u16 = undefined,
        /// rendering fails instead of allocating if this buffer is too small
        render_buf: [caps.max_render_bytes]u8 = undefined,
        log_text: [caps.max_logs][caps.max_log_bytes]u8 = undefined,
        message_bytes: [caps.max_message_bytes]u8 = undefined,
        input_buf: [caps.max_input_bytes]u8 = undefined,
        log_symbol_ids: [caps.max_logs]SymbolId = undefined,
    };
}

const RenderBuffer = struct {
    writer: std.Io.Writer,

    fn init(buffer: []u8) RenderBuffer {
        return .{ .writer = .fixed(buffer) };
    }

    fn bytes(self: *const RenderBuffer) []u8 {
        return self.writer.buffered();
    }

    fn write(self: *RenderBuffer, bytes_to_write: []const u8) RenderError!void {
        self.writer.writeAll(bytes_to_write) catch return error.NoSpaceLeft;
    }

    fn writeMany(self: *RenderBuffer, parts: []const []const u8) RenderError!void {
        for (parts) |part| try self.write(part);
    }

    fn print(self: *RenderBuffer, comptime fmt: []const u8, args: anytype) RenderError!void {
        self.writer.print(fmt, args) catch return error.NoSpaceLeft;
    }
};

pub fn Screen(comptime caps: Caps) type {
    caps.validate();
    const StorageType = Storage(caps);

    return struct {
        const Self = @This();

        writer: *std.Io.Writer,
        storage: *StorageType,
        theme: *const theme_mod.Theme,

        status_prefix: []const u8 = "",
        status_text: []const u8 = "",
        prompt_message: []const u8 = "",
        prompt_details: []const []const u8 = &.{},

        input_fd: std.posix.fd_t = std.posix.STDIN_FILENO,
        message_len: u16 = 0,
        previous_render_lines: u16 = 0,
        log_start: u8 = 0,
        log_len: u8 = 0,
        mode: ScreenMode = .normal,
        message_style: MessageStyleId = theme_mod.default_message_style,
        prompt_choice: PromptChoice = .no,
        clear_mode: ClearMode = .preserve,
        color_mode: ansi.ColorMode = .escape_codes,

        pub fn init(writer: *std.Io.Writer, storage: *StorageType, options: ScreenOptions) InitError!Self {
            const active_theme = options.theme orelse &theme_mod.default_theme;
            try validateTheme(active_theme);
            return .{
                .writer = writer,
                .storage = storage,
                .theme = active_theme,
                .input_fd = options.input_fd,
                .clear_mode = options.clear_mode,
                .color_mode = options.color_mode,
            };
        }

        pub fn start(self: *Self) RenderError!void {
            try self.hideCursor();
            try self.render();
        }

        pub fn stop(self: *Self) RenderError!void {
            self.mode = .normal;
            self.resetPreserveRenderState();
            try self.showCursor();
            try self.flush();
        }

        pub fn setMessage(self: *Self, options: MessageView) RenderError!void {
            try self.update(.{ .message = options });
        }

        pub fn setStatus(self: *Self, options: StatusView) RenderError!void {
            try self.update(.{ .status = options });
        }

        pub fn clearStatus(self: *Self) RenderError!void {
            self.status_prefix = "";
            self.status_text = "";
            if (self.mode == .status) self.mode = .normal;
            try self.render();
        }

        pub fn update(self: *Self, options: ScreenUpdate) RenderError!void {
            if (options.message) |message| try self.writeMessage(message.text, message.style);
            if (options.status) |status| {
                self.status_prefix = status.prefix;
                self.status_text = status.text;
                self.mode = .status;
            }
            try self.render();
        }

        pub fn confirm(self: *Self, prompt_text: []const u8, initial_value: bool, details: []const []const u8) ConfirmError!bool {
            self.prompt_message = prompt_text;
            self.prompt_details = details;
            self.prompt_choice = PromptChoice.fromBool(initial_value);
            self.mode = .confirm;
            try self.render();

            const raw = try prompt.enterRawModeFd(self.input_fd);
            var raw_state: RawModeState = .active;

            while (true) {
                const action = readConfirmActionFromFd(self.input_fd) catch |err| {
                    try restoreRawMode(raw, &raw_state);
                    return err;
                };

                switch (action) {
                    .toggle => {
                        if (self.mode == .confirm) self.prompt_choice = self.prompt_choice.toggled();
                        self.render() catch |err| {
                            try restoreRawMode(raw, &raw_state);
                            return err;
                        };
                    },
                    .yes => {
                        try restoreRawMode(raw, &raw_state);
                        return try self.finishConfirm(prompt_text, true);
                    },
                    .no => {
                        try restoreRawMode(raw, &raw_state);
                        return try self.finishConfirm(prompt_text, false);
                    },
                    .accept => {
                        try restoreRawMode(raw, &raw_state);
                        return try self.finishConfirm(prompt_text, self.prompt_choice.toBool());
                    },
                    .cancel => {
                        try restoreRawMode(raw, &raw_state);
                        self.mode = .normal;
                        try self.appendLogFmt(.failure, "Operation cancelled.", .{});
                        try self.render();
                        return error.Cancelled;
                    },
                    .other => {},
                }
            }
        }

        pub fn log(self: *Self, symbol_id: SymbolId, comptime fmt: []const u8, args: anytype) RenderError!void {
            try self.appendLogFmt(symbol_id, fmt, args);
            try self.render();
        }

        pub fn text(self: *Self, options: TextPrompt) TextError![]const u8 {
            self.mode = .normal;
            try self.renderInputPrompt();
            try self.showCursor();
            var out = RenderBuffer.init(&self.storage.render_buf);
            try self.writeSymbol(&out, .prompt);
            try out.writeMany(&.{ " ", options.message });
            if (options.placeholder.len != 0) {
                try out.write(" ");
                try self.writeStyled(&out, .{ .text = "(", .style = style_dim });
                try self.writeStyled(&out, .{ .text = options.placeholder, .style = style_dim });
                try self.writeStyled(&out, .{ .text = ")", .style = style_dim });
            }
            try out.write(" ");
            try self.emitBytes(out.bytes());
            try self.flush();

            const len = prompt.readLineFromFd(self.input_fd, &self.storage.input_buf) catch |err| switch (err) {
                error.InputReadFailed => {
                    try self.hideCursor();
                    return error.InputReadFailed;
                },
                error.NoSpaceLeft => {
                    try self.hideCursor();
                    return error.NoSpaceLeft;
                },
            };
            self.noteExternalLine();
            try self.hideCursor();
            return std.mem.trim(u8, self.storage.input_buf[0..len], " \t\r\n");
        }

        fn finishConfirm(self: *Self, prompt_text: []const u8, answer: bool) RenderError!bool {
            self.mode = .normal;
            try self.log(.success, "{s} {s}", .{ prompt_text, if (answer) "Yes" else "No" });
            return answer;
        }

        fn writeMessage(self: *Self, content: []const u8, style_id: MessageStyleId) RenderError!void {
            if (content.len > self.storage.message_bytes.len) return error.NoSpaceLeft;
            @memcpy(self.storage.message_bytes[0..content.len], content);
            self.message_len = @intCast(content.len);
            self.message_style = style_id;
        }

        fn messageSlice(self: *const Self) []const u8 {
            return self.storage.message_bytes[0..@as(usize, self.message_len)];
        }

        fn appendLogFmt(self: *Self, symbol_id: SymbolId, comptime fmt: []const u8, args: anytype) RenderError!void {
            const index = self.nextLogIndex();
            self.storage.log_symbol_ids[index] = symbol_id;
            var fixed = std.Io.Writer.fixed(&self.storage.log_text[index]);
            fixed.print(fmt, args) catch return error.NoSpaceLeft;
            self.storage.log_lens[index] = @intCast(fixed.end);
        }

        fn nextLogIndex(self: *Self) usize {
            if (self.log_len < caps.max_logs) {
                const index = (self.log_start + self.log_len) % caps.max_logs;
                self.log_len += 1;
                return index;
            }

            const index = self.log_start;
            self.log_start = @intCast((@as(usize, self.log_start) + 1) % caps.max_logs);
            return index;
        }

        fn render(self: *Self) RenderError!void {
            var out = RenderBuffer.init(&self.storage.render_buf);
            try self.beginRender(&out);
            try self.writeStyled(&out, self.theme.symbols.badge);
            try out.write("\n\n");

            const current_message = self.messageSlice();
            try self.renderMessage(&out, current_message, self.message_style);
            try out.write("\n");
            try self.writeStyled(&out, self.theme.symbols.divider);
            try out.write("\n");

            try self.renderLogs(&out);
            try self.renderStatus(&out);
            try self.renderConfirmPrompt(&out);
            try out.write("\n");
            try self.endRender(out.bytes());
        }

        fn renderInputPrompt(self: *Self) RenderError!void {
            var out = RenderBuffer.init(&self.storage.render_buf);
            try self.beginRender(&out);
            try self.writeStyled(&out, self.theme.symbols.badge);
            try out.write("\n\n");

            const current_message = self.messageSlice();
            try self.renderMessage(&out, current_message, self.message_style);
            try out.write("\n");
            try self.writeStyled(&out, self.theme.symbols.divider);
            try out.write("\n\n");
            try self.endRender(out.bytes());
        }

        fn renderMessage(self: *Self, out: *RenderBuffer, message: []const u8, style_id: MessageStyleId) RenderError!void {
            try self.renderSpeaker(out, message, style_id);
        }

        fn renderSpeaker(self: *Self, out: *RenderBuffer, message: []const u8, style_id: MessageStyleId) RenderError!void {
            const speaker_frame = self.theme.frame(style_id);
            const message_style = self.theme.styleForMessageStyle(style_id);

            if (speaker_frame.lines[0].len != 0) {
                try self.writeStyled(out, .{ .text = speaker_frame.lines[0], .style = message_style });
                try out.write("  ");
            }
            try self.writeStyled(out, self.theme.speaker.label);
            try out.write(":\n");

            if (speaker_frame.lines[1].len != 0) {
                try self.writeStyled(out, .{ .text = speaker_frame.lines[1], .style = message_style });
                try out.write("  ");
            }
            try self.writeStyled(out, .{ .text = message, .style = message_style });
            try out.write("\n");

            if (speaker_frame.lines[2].len != 0) {
                try self.writeStyled(out, .{ .text = speaker_frame.lines[2], .style = message_style });
                try out.write("\n");
            }
            if (speaker_frame.lines[3].len != 0) {
                try self.writeStyled(out, .{ .text = speaker_frame.lines[3], .style = message_style });
                try out.write("\n");
            }
        }

        fn writeSymbol(self: *Self, out: *RenderBuffer, symbol_id: SymbolId) RenderError!void {
            try self.writeStyled(out, self.theme.symbol(symbol_id));
        }

        fn writeStyled(self: *Self, out: *RenderBuffer, value: theme_mod.StyledText) RenderError!void {
            try self.writeStyleStart(out, value.style);
            try out.write(value.text);
            try self.writeStyleEnd(out, value.style);
        }

        fn writeStyleStart(self: *Self, out: *RenderBuffer, style: theme_mod.Style) RenderError!void {
            for (style.codes) |code_id| try out.write(self.color(code_id));
        }

        fn writeStyleEnd(self: *Self, out: *RenderBuffer, style: theme_mod.Style) RenderError!void {
            if (style.codes.len != 0) try out.write(self.color(.reset));
        }

        fn color(self: *Self, color_id: theme_mod.ColorId) []const u8 {
            return ansi.code(self.color_mode, self.theme.color(color_id));
        }

        fn beginRender(self: *Self, out: *RenderBuffer) RenderError!void {
            // render into caller-owned storage first; the terminal sees one write per frame
            switch (self.clear_mode) {
                .screen => try out.write(ansi.clear_home),
                .preserve => try self.appendClearPreviousRender(out),
            }
        }

        fn endRender(self: *Self, frame_bytes: []const u8) RenderError!void {
            try self.emitBytes(frame_bytes);
            self.previous_render_lines = countNewlines(frame_bytes);
            try self.flush();
        }

        fn appendClearPreviousRender(self: *Self, out: *RenderBuffer) RenderError!void {
            if (self.previous_render_lines == 0) return;

            try appendMoveUpToLineStart(out, self.previous_render_lines);
            var i: u16 = 0;
            while (i < self.previous_render_lines) : (i += 1) {
                try out.write(ansi.clear_line);
                if (i + 1 < self.previous_render_lines) try out.write(ansi.cursor_next_line);
            }
            if (self.previous_render_lines > 1) {
                try appendMoveUpToLineStart(out, self.previous_render_lines - 1);
            }
        }

        fn noteExternalLine(self: *Self) void {
            if (self.clear_mode != .preserve) return;
            if (self.previous_render_lines == std.math.maxInt(u16)) return;
            self.previous_render_lines += 1;
        }

        fn resetPreserveRenderState(self: *Self) void {
            // after stop don't rewind on the next render (the user may have printed new rows)
            self.previous_render_lines = 0;
        }

        fn renderLogs(self: *Self, out: *RenderBuffer) RenderError!void {
            if (self.log_len == 0) return;

            var i: usize = 0;
            while (i < self.log_len) : (i += 1) {
                const index = (@as(usize, self.log_start) + i) % caps.max_logs;
                try self.writeSymbol(out, self.storage.log_symbol_ids[index]);
                try out.writeMany(&.{
                    "  ",
                    self.storage.log_text[index][0..@as(usize, self.storage.log_lens[index])],
                    "\n",
                });
            }
            try out.write("\n");
        }

        fn renderStatus(self: *Self, out: *RenderBuffer) RenderError!void {
            if (self.mode != .status) return;
            if (self.status_prefix.len != 0) try out.writeMany(&.{ self.status_prefix, "  " });
            try out.writeMany(&.{ self.status_text, "\n\n" });
        }

        fn renderConfirmPrompt(self: *Self, out: *RenderBuffer) RenderError!void {
            if (self.mode != .confirm) return;
            try self.writeStyled(out, .{ .text = self.prompt_message, .style = style_bold });
            try out.write("\n");
            for (self.prompt_details) |detail| {
                try out.writeMany(&.{ "   ", detail, "\n" });
            }
            try out.write("\n   ");

            if (self.prompt_choice == .yes) {
                try self.writeStyled(out, .{ .text = " Yes ", .style = style_confirm_active });
            } else {
                try self.writeStyled(out, .{ .text = " Yes ", .style = style_dim });
            }

            try out.write(" ");
            try self.writeStyled(out, .{ .text = "/", .style = style_dim });
            try out.write(" ");

            if (self.prompt_choice == .yes) {
                try self.writeStyled(out, .{ .text = " No ", .style = style_dim });
            } else {
                try self.writeStyled(out, .{ .text = " No ", .style = style_confirm_active });
            }

            try out.write("\n\n");
        }

        fn hideCursor(self: *Self) RenderError!void {
            try self.emitBytes(ansi.hide_cursor);
        }

        fn showCursor(self: *Self) RenderError!void {
            try self.emitBytes(ansi.show_cursor);
        }

        fn emitBytes(self: *Self, bytes: []const u8) RenderError!void {
            self.writer.writeAll(bytes) catch return error.WriteFailed;
        }

        fn flush(self: *Self) RenderError!void {
            self.writer.flush() catch return error.FlushFailed;
        }
    };
}

fn validateTheme(active_theme: *const theme_mod.Theme) InitError!void {
    if (active_theme.speaker.label.text.len == 0) return error.InvalidTheme;
}

fn appendMoveUpToLineStart(out: *RenderBuffer, rows: u16) RenderError!void {
    if (rows == 0) return;
    try out.print("\x1b[{d}F", .{rows});
}

fn countNewlines(bytes: []const u8) u16 {
    var lines: u16 = 0;
    for (bytes) |byte| {
        if (byte == '\n' and lines < std.math.maxInt(u16)) lines += 1;
    }
    return lines;
}

fn restoreRawMode(raw: prompt.RawMode, raw_state: *RawModeState) prompt.RawModeError!void {
    if (raw_state.* == .restored) return;
    try raw.restore();
    raw_state.* = .restored;
}

fn readConfirmActionFromFd(fd: std.posix.fd_t) prompt.ReadError!ConfirmAction {
    const byte = try prompt.readByteFromFd(fd);
    if (byte != 0x1b) return parseConfirmAction(&.{byte});

    var escape: [3]u8 = .{ byte, 0, 0 };
    escape[1] = try prompt.readByteFromFd(fd);
    escape[2] = try prompt.readByteFromFd(fd);
    return parseConfirmAction(&escape);
}

fn parseConfirmAction(bytes: []const u8) ConfirmAction {
    if (bytes.len == 0) return .other;
    return switch (bytes[0]) {
        0x03 => .cancel,
        '\t' => .toggle,
        '\r', '\n' => .accept,
        'y', 'Y' => .yes,
        'n', 'N' => .no,
        0x1b => parseConfirmEscapeAction(bytes),
        else => .other,
    };
}

fn parseConfirmEscapeAction(bytes: []const u8) ConfirmAction {
    if (bytes.len < 3 or bytes[1] != '[') return .other;
    return switch (bytes[2]) {
        'D', 'C' => .toggle,
        else => .other,
    };
}

test "screen color mode suppresses theme styling" {
    const TestCaps = Caps{ .max_render_bytes = 4096 };
    var storage: Storage(TestCaps) = .{};
    var output: [4096]u8 = undefined;
    var writer = std.Io.Writer.fixed(&output);

    var screen = try Screen(TestCaps).init(&writer, &storage, .{
        .color_mode = .no_color,
    });
    try screen.setMessage(.{ .text = "hello" });

    const bytes = writer.buffered();
    try std.testing.expect(std.mem.indexOf(u8, bytes, ansi.cyan) == null);
    try std.testing.expect(std.mem.indexOf(u8, bytes, ansi.bg_cyan) == null);
    try std.testing.expect(std.mem.indexOf(u8, bytes, ansi.reset) == null);
}

test "confirm action parser handles confirm controls" {
    try std.testing.expectEqual(ConfirmAction.toggle, parseConfirmAction("\x1b[D"));
    try std.testing.expectEqual(ConfirmAction.toggle, parseConfirmAction("\x1b[C"));
    try std.testing.expectEqual(ConfirmAction.toggle, parseConfirmAction("\t"));
    try std.testing.expectEqual(ConfirmAction.yes, parseConfirmAction("y"));
    try std.testing.expectEqual(ConfirmAction.yes, parseConfirmAction("Y"));
    try std.testing.expectEqual(ConfirmAction.no, parseConfirmAction("n"));
    try std.testing.expectEqual(ConfirmAction.no, parseConfirmAction("N"));
    try std.testing.expectEqual(ConfirmAction.accept, parseConfirmAction("\n"));
    try std.testing.expectEqual(ConfirmAction.accept, parseConfirmAction("\r"));
    try std.testing.expectEqual(ConfirmAction.cancel, parseConfirmAction(&.{0x03}));
}

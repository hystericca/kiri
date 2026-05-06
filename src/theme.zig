const ansi = @import("ansi.zig");

pub const MessageStyleId = enum(u8) {
    style0,
    style1,
    style2,
    style3,
    style4,
};

pub const message_style_count = 5;
pub const default_message_style: MessageStyleId = .style0;

pub const ColorId = enum(u8) {
    reset,
    bold,
    dim,
    black,
    red,
    green,
    yellow,
    cyan,
    magenta,
    bg_green,
    bg_cyan,
};

/// A small list of ANSI color/style IDs. The IDs are resolved by the renderer,
/// so themes remain data and `.no_color` can suppress styling.
pub const Style = struct {
    codes: []const ColorId = &.{},
};

/// Text plus optional style. Built-in themes use static storage; custom themes
/// may borrow any storage that outlives the screen.
pub const StyledText = struct {
    text: []const u8,
    style: Style = .{},
};

pub const SymbolId = enum(u8) {
    info,
    success,
    detail,
    failure,
    prompt,
};

pub const ColorTable = struct {
    reset: []const u8,
    bold: []const u8,
    dim: []const u8,
    black: []const u8,
    red: []const u8,
    green: []const u8,
    yellow: []const u8,
    cyan: []const u8,
    magenta: []const u8,
    bg_green: []const u8,
    bg_cyan: []const u8,

    pub fn get(self: *const ColorTable, id: ColorId) []const u8 {
        return switch (id) {
            .reset => self.reset,
            .bold => self.bold,
            .dim => self.dim,
            .black => self.black,
            .red => self.red,
            .green => self.green,
            .yellow => self.yellow,
            .cyan => self.cyan,
            .magenta => self.magenta,
            .bg_green => self.bg_green,
            .bg_cyan => self.bg_cyan,
        };
    }
};

pub const SymbolTable = struct {
    badge: StyledText,
    divider: StyledText,
    info: StyledText,
    success: StyledText,
    detail: StyledText,
    failure: StyledText,
    prompt: StyledText,

    pub fn get(self: *const SymbolTable, id: SymbolId) StyledText {
        return switch (id) {
            .info => self.info,
            .success => self.success,
            .detail => self.detail,
            .failure => self.failure,
            .prompt => self.prompt,
        };
    }
};

pub const SpeakerFrame = struct {
    lines: [4][]const u8,
};

pub const Speaker = struct {
    label: StyledText,
    frames: [message_style_count]SpeakerFrame,
    message_styles: [message_style_count]Style,
};

pub const Theme = struct {
    colors: ColorTable,
    symbols: SymbolTable,
    speaker: Speaker,

    pub fn color(self: *const Theme, id: ColorId) []const u8 {
        return self.colors.get(id);
    }

    pub fn symbol(self: *const Theme, id: SymbolId) StyledText {
        return self.symbols.get(id);
    }

    pub fn frame(self: *const Theme, style_id: MessageStyleId) SpeakerFrame {
        return self.speaker.frames[@intFromEnum(style_id)];
    }

    pub fn styleForMessageStyle(self: *const Theme, style_id: MessageStyleId) Style {
        return self.speaker.message_styles[@intFromEnum(style_id)];
    }
};

const style_badge: Style = .{ .codes = &.{ .bg_cyan, .black } };
const style_divider: Style = .{ .codes = &.{.dim} };
const style_info: Style = .{ .codes = &.{.cyan} };
const style_success: Style = .{ .codes = &.{.green} };
const style_detail: Style = .{ .codes = &.{.dim} };
const style_failure: Style = .{ .codes = &.{.red} };
const style_prompt: Style = .{ .codes = &.{.cyan} };
const style_label: Style = .{ .codes = &.{ .bold, .cyan } };
const style_magenta: Style = .{ .codes = &.{.magenta} };

const colors: ColorTable = .{
    .reset = ansi.reset,
    .bold = ansi.bold,
    .dim = ansi.dim,
    .black = ansi.black,
    .red = ansi.red,
    .green = ansi.green,
    .yellow = ansi.yellow,
    .cyan = ansi.cyan,
    .magenta = ansi.magenta,
    .bg_green = ansi.bg_green,
    .bg_cyan = ansi.bg_cyan,
};

const empty_speaker: SpeakerFrame = .{ .lines = .{ "", "", "", "" } };

const speaker_frames = [_]SpeakerFrame{
    empty_speaker,
    empty_speaker,
    empty_speaker,
    empty_speaker,
    empty_speaker,
};

const message_styles = [_]Style{
    style_info,
    style_magenta,
    style_success,
    style_detail,
    style_info,
};

pub const default_theme: Theme = .{
    .colors = colors,
    .symbols = .{
        .badge = .{ .text = " kiri ", .style = style_badge },
        .divider = .{ .text = "──────────────────────────────────────────────────────────", .style = style_divider },
        .info = .{ .text = "◇", .style = style_info },
        .success = .{ .text = "◆", .style = style_success },
        .detail = .{ .text = "│", .style = style_detail },
        .failure = .{ .text = "■", .style = style_failure },
        .prompt = .{ .text = "?", .style = style_prompt },
    },
    .speaker = .{
        .label = .{ .text = "kiri", .style = style_label },
        .frames = speaker_frames,
        .message_styles = message_styles,
    },
};

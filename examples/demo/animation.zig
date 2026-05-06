const std = @import("std");
const kiri = @import("kiri");

const ansi = kiri.ansi;

pub const RevealOptions = struct {
    chars_per_second: u16 = 34,
    min_duration_ms: u32 = 260,
    frame_ms: u16 = 16,
    cursor_frame_ms: u16 = 16,
};

pub const RevealMessage = struct {
    text: []const u8,
    style: kiri.MessageStyleId,
    reveal: RevealOptions = .{},
};

pub const Phase = struct {
    label: []const u8,
    chatter: []const []const u8 = &.{},
    reveal: RevealOptions = .{},
    duration_ms: u32 = 900,
    message_style: kiri.MessageStyleId,
};

const RevealFrame = struct {
    visible: u16,
    cursor_frame: u8,
    done: bool,
};

const Reveal = struct {
    start_ms: u64,
    duration_ms: u32,
    total: u16,
    cursor_frame_count: u8,
    options: RevealOptions,

    fn init(now_ms: u64, total: u16, cursor_frame_count: usize, options: RevealOptions) Reveal {
        return .{
            .start_ms = now_ms,
            .duration_ms = revealDurationMs(total, options.chars_per_second, options.min_duration_ms),
            .total = total,
            .cursor_frame_count = @intCast(@min(cursor_frame_count, std.math.maxInt(u8))),
            .options = options,
        };
    }

    fn elapsed(self: Reveal, now_ms: u64) u64 {
        return if (now_ms > self.start_ms) now_ms - self.start_ms else 0;
    }

    fn frame(self: Reveal, now_ms: u64) RevealFrame {
        const elapsed_ms = self.elapsed(now_ms);
        return .{
            .visible = visibleForReveal(elapsed_ms, .{
                .duration_ms = self.duration_ms,
                .total = self.total,
            }),
            .cursor_frame = frameForElapsed(elapsed_ms, self.options.cursor_frame_ms, self.cursor_frame_count),
            .done = elapsed_ms >= self.duration_ms,
        };
    }

    fn nextElapsedMs(self: Reveal, elapsed_ms: u64) u64 {
        var next_ms = nextFrameDueMs(elapsed_ms, self.options.frame_ms);
        if (self.cursor_frame_count != 0) {
            next_ms = @min(next_ms, nextFrameDueMs(elapsed_ms, self.options.cursor_frame_ms));
        }
        return next_ms;
    }
};

const RevealMotion = struct {
    duration_ms: u32,
    total: u16,
};

const ChatterState = enum(u8) {
    waiting,
    active,
    drained,
};

const RenderState = enum(u8) {
    clean,
    dirty,
};

const cursor_hidden = std.math.maxInt(u8);
const phase_frame_ms = 16;
const spinner_frame_ms = 48;
const chatter_pause_ms = 700;
const fixed_one: u32 = 1 << 16;

const spinner_frames = [_][]const u8{
    ansi.magenta ++ "⠋" ++ ansi.reset,
    ansi.magenta ++ "⠙" ++ ansi.reset,
    ansi.magenta ++ "⠹" ++ ansi.reset,
    ansi.magenta ++ "⠸" ++ ansi.reset,
    ansi.magenta ++ "⠼" ++ ansi.reset,
    ansi.magenta ++ "⠴" ++ ansi.reset,
    ansi.magenta ++ "⠦" ++ ansi.reset,
    ansi.magenta ++ "⠧" ++ ansi.reset,
    ansi.magenta ++ "⠇" ++ ansi.reset,
    ansi.magenta ++ "⠏" ++ ansi.reset,
};

const cursor_frames = [_][]const u8{
    ansi.dim ++ "▏" ++ ansi.reset,
    ansi.cyan ++ "▏" ++ ansi.reset,
    ansi.cyan ++ "▎" ++ ansi.reset,
    ansi.cyan ++ "▌" ++ ansi.reset,
    ansi.bold ++ ansi.cyan ++ "▌" ++ ansi.reset,
    ansi.cyan ++ "▋" ++ ansi.reset,
    ansi.cyan ++ "▌" ++ ansi.reset,
    ansi.cyan ++ "▎" ++ ansi.reset,
    ansi.cyan ++ "▏" ++ ansi.reset,
    ansi.dim ++ "▏" ++ ansi.reset,
};

pub fn revealMessage(io: std.Io, ui: anytype, options: RevealMessage) !void {
    var scratch: [2048]u8 = undefined;
    try revealInto(io, ui, options.text, options.style, options.reveal, &scratch);
}

pub fn runPhase(io: std.Io, ui: anytype, options: Phase) !void {
    if (options.chatter.len > std.math.maxInt(u8)) return error.NoSpaceLeft;

    var scratch: [2048]u8 = undefined;
    var chatter_index: u8 = 0;
    var chatter_start_ms: u32 = 0;
    var next_chatter_ms: u32 = 0;
    var chatter_state: ChatterState = .waiting;
    var render_state: RenderState = .dirty;
    var current_chatter: []const u8 = "";
    var reveal: Reveal = .init(0, 0, cursor_frames.len, options.reveal);
    var message_frame: []const u8 = "";

    const start_ms = nowMs(io);
    var elapsed: u32 = 0;
    while (elapsed < options.duration_ms) {
        elapsed = elapsedSince(start_ms, nowMs(io), options.duration_ms);

        if (options.chatter.len != 0 and elapsed >= next_chatter_ms and chatter_state == .waiting) {
            chatter_state = if (chatter_index < options.chatter.len) .active else .drained;
            if (chatter_state == .active) {
                current_chatter = options.chatter[chatter_index];
                chatter_index += 1;
                chatter_start_ms = elapsed;
                reveal = .init(start_ms + chatter_start_ms, visibleTotal(current_chatter), cursor_frames.len, options.reveal);
                render_state = .dirty;
            }
        }

        var cursor_frame: u8 = cursor_hidden;
        if (chatter_state == .active) {
            const reveal_frame = reveal.frame(start_ms + elapsed);
            cursor_frame = if (cursor_frames.len == 0) cursor_hidden else reveal_frame.cursor_frame;
            message_frame = try messageFrame(current_chatter, reveal_frame.visible, cursor_frame, &scratch);

            if (reveal_frame.done) {
                chatter_state = .waiting;
                next_chatter_ms = elapsed + chatter_pause_ms;
                cursor_frame = cursor_hidden;
                message_frame = try messageFrame(current_chatter, reveal.total, cursor_frame, &scratch);
            }
            render_state = .dirty;
        }

        const spinner_frame = frameForElapsed(elapsed, spinner_frame_ms, spinner_frames.len);
        if (render_state == .dirty) {
            if (chatter_state == .active or message_frame.len != 0) {
                try ui.update(.{
                    .message = .{ .text = message_frame, .style = options.message_style },
                    .status = .{ .prefix = spinner_frames[spinner_frame], .text = options.label },
                });
            } else {
                try ui.setStatus(.{ .prefix = spinner_frames[spinner_frame], .text = options.label });
            }
            render_state = .clean;
        } else {
            try ui.setStatus(.{ .prefix = spinner_frames[spinner_frame], .text = options.label });
        }

        if (elapsed >= options.duration_ms) break;

        const remaining = options.duration_ms - elapsed;
        var next_event_ms = elapsed + @min(remaining, phase_frame_ms);
        const next_spinner_ms: u32 = @intCast(nextFrameDueMs(elapsed, spinner_frame_ms));
        if (next_spinner_ms > elapsed) next_event_ms = @min(next_event_ms, next_spinner_ms);
        if (chatter_state == .active) {
            const next_reveal_ms: u32 = @intCast(reveal.nextElapsedMs(elapsed - chatter_start_ms));
            next_event_ms = @min(next_event_ms, chatter_start_ms + next_reveal_ms);
        }
        if (chatter_state == .waiting and options.chatter.len != 0 and next_chatter_ms > elapsed) {
            next_event_ms = @min(next_event_ms, next_chatter_ms);
        }
        try sleepUntilNextFrame(io, elapsed, next_event_ms, phase_frame_ms);
    }

    try ui.clearStatus();
    try ui.log(.success, "{s}", .{options.label});
}

fn revealInto(
    io: std.Io,
    ui: anytype,
    message: []const u8,
    style: kiri.MessageStyleId,
    options: RevealOptions,
    scratch: []u8,
) !void {
    const reveal = Reveal.init(nowMs(io), visibleTotal(message), cursor_frames.len, options);

    var visible: u16 = 0;
    var cursor_frame: u8 = if (cursor_frames.len == 0) cursor_hidden else 0;
    try ui.setMessage(.{ .text = try messageFrame(message, visible, cursor_frame, scratch), .style = style });

    while (visible < reveal.total) {
        const now_ms = nowMs(io);
        const frame = reveal.frame(now_ms);
        const next_cursor_frame = if (cursor_frames.len == 0) cursor_hidden else frame.cursor_frame;
        if (frame.visible != visible or next_cursor_frame != cursor_frame) {
            visible = frame.visible;
            cursor_frame = next_cursor_frame;
            try ui.setMessage(.{ .text = try messageFrame(message, visible, cursor_frame, scratch), .style = style });
        }

        const elapsed_ms = reveal.elapsed(now_ms);
        try sleepUntilNextFrame(io, elapsed_ms, reveal.nextElapsedMs(elapsed_ms), options.frame_ms);
    }

    try ui.setMessage(.{ .text = message, .style = style });
}

fn messageFrame(message: []const u8, visible: u16, cursor_frame: u8, scratch: []u8) ![]const u8 {
    const sliced = try kiri.text.sliceVisibleText(message, visible, scratch);
    var out_len = sliced.len;
    if (cursor_frame != cursor_hidden and cursor_frames.len != 0) {
        try kiri.text.appendBytes(scratch, &out_len, cursor_frames[cursor_frame]);
    }
    return scratch[0..out_len];
}

fn visibleTotal(message: []const u8) u16 {
    return @intCast(@min(kiri.text.visibleLength(message), std.math.maxInt(u16)));
}

fn elapsedSince(start_ms: u64, now_ms: u64, max_ms: u32) u32 {
    const elapsed_ms = if (now_ms > start_ms) now_ms - start_ms else 0;
    return @intCast(@min(elapsed_ms, @as(u64, max_ms)));
}

fn revealDurationMs(total: u16, cps: u16, min_duration_ms: u32) u32 {
    if (total == 0 or cps == 0) return 0;
    const duration = (@as(u32, total) * 1000 + @as(u32, cps) - 1) / @as(u32, cps);
    return @max(duration, min_duration_ms);
}

fn visibleForReveal(elapsed_ms: u64, reveal: RevealMotion) u16 {
    if (reveal.total == 0) return 0;
    if (elapsed_ms >= reveal.duration_ms) return reveal.total;

    const t = ratioQ16(elapsed_ms, reveal.duration_ms);
    const eased = smoothStepQ16(t);
    const visible = (@as(u64, reveal.total) * eased + fixed_one - 1) >> 16;
    return @intCast(@min(visible, @as(u64, reveal.total)));
}

fn ratioQ16(elapsed_ms: u64, duration_ms: u32) u32 {
    if (duration_ms == 0) return fixed_one;
    const scaled = (elapsed_ms * fixed_one) / @as(u64, duration_ms);
    return @intCast(@min(scaled, fixed_one));
}

fn smoothStepQ16(t: u32) u32 {
    const t2 = mulQ16(t, t);
    return mulQ16(t2, 3 * fixed_one - 2 * t);
}

fn mulQ16(a: u32, b: u32) u32 {
    return @intCast((@as(u64, a) * b) >> 16);
}

fn frameForElapsed(elapsed_ms: u64, frame_ms: u32, frame_count: usize) u8 {
    if (frame_count == 0 or frame_ms == 0) return 0;
    return @intCast((elapsed_ms / frame_ms) % frame_count);
}

fn nextFrameDueMs(elapsed_ms: u64, frame_ms: u32) u64 {
    if (frame_ms == 0) return elapsed_ms + 1;
    const frame = @as(u64, frame_ms);
    return ((elapsed_ms / frame) + 1) * frame;
}

fn sleepUntilNextFrame(io: std.Io, elapsed_ms: u64, next_event_ms: u64, max_sleep_ms: u32) !void {
    const until_event = if (next_event_ms > elapsed_ms) next_event_ms - elapsed_ms else 1;
    const sleep_ms: u32 = @intCast(@min(until_event, max_sleep_ms));
    std.Io.sleep(io, std.Io.Duration.fromMilliseconds(@max(sleep_ms, 1)), .awake) catch return error.SleepFailed;
}

fn nowMs(io: std.Io) u64 {
    const now = std.Io.Clock.Timestamp.now(io, .awake);
    return @intCast(@divFloor(now.raw.nanoseconds, std.time.ns_per_ms));
}

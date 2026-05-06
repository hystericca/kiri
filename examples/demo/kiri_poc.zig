const kiri = @import("kiri");
const ansi = kiri.ansi;
const animation = @import("animation.zig");

pub const Styles = struct {
    pub const neutral = kiri.MessageStyleId.style0;
    pub const working = kiri.MessageStyleId.style1;
    pub const question = kiri.MessageStyleId.style2;
    pub const success = kiri.MessageStyleId.style3;
    pub const muted = kiri.MessageStyleId.style4;
};

pub const smooth_reveal: animation.RevealOptions = .{
    .chars_per_second = 34,
    .min_duration_ms = 260,
    .frame_ms = 16,
    .cursor_frame_ms = 16,
};

pub const initial_message =
    "time to " ++ ansi.highlight_start ++ "meow" ++ ansi.highlight_end ++ " at some flacs";

pub const boring_chatter = [_][]const u8{
    "sniffing for " ++ ansi.highlight_start ++ "album" ++ ansi.highlight_end ++ " folders.",
    "checking existing " ++ ansi.highlight_start ++ "tags" ++ ansi.highlight_end ++ ".",
    "asking " ++ ansi.highlight_start ++ "MusicBrainz" ++ ansi.highlight_end ++ " politely.",
    "holding uncertain matches for " ++ ansi.highlight_start ++ "review" ++ ansi.highlight_end ++ ".",
};

pub const default_boring_chatter: []const []const u8 = &boring_chatter;

pub fn intro(io: anytype, ui: anytype) !void {
    try animation.revealMessage(io, ui, .{
        .text = initial_message,
        .style = Styles.working,
        .reveal = smooth_reveal,
    });
}

pub fn revealMessage(io: anytype, ui: anytype, options: animation.RevealMessage) !void {
    try animation.revealMessage(io, ui, options);
}

pub fn runPhase(io: anytype, ui: anytype, options: animation.Phase) !void {
    try animation.runPhase(io, ui, options);
}

pub fn showPlan(ui: anytype, folder: []const u8) !void {
    try ui.log(
        .info,
        ansi.bold ++ "folder" ++ ansi.reset ++ " " ++ ansi.cyan ++ "{s}" ++ ansi.reset,
        .{folder},
    );
}

pub fn showReleaseDirectories(ui: anytype, directory_paths: []const []const u8) !void {
    const label: []const u8 = if (directory_paths.len == 1) "release directory" else "release directories";
    try ui.log(
        .success,
        "found " ++ ansi.bold ++ "{d}" ++ ansi.reset ++ " {s}",
        .{ directory_paths.len, label },
    );

    for (directory_paths) |directory_path| {
        try ui.log(
            .detail,
            ansi.cyan ++ "{s}" ++ ansi.reset,
            .{directory_path},
        );
    }
}

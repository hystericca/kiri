/// controls whether Kiri helpers emit terminal color escape codes
pub const ColorMode = enum(u8) {
    no_color,
    escape_codes,
};

pub const reset = "\x1b[0m";
pub const bold = "\x1b[1m";
pub const dim = "\x1b[2m";

pub const black = "\x1b[30m";
pub const red = "\x1b[31m";
pub const green = "\x1b[32m";
pub const yellow = "\x1b[33m";
pub const cyan = "\x1b[36m";
pub const magenta = "\x1b[35m";

pub const bg_green = "\x1b[42m";
pub const bg_cyan = "\x1b[46m";

pub const clear_home = "\x1b[H\x1b[J";
pub const clear_line = "\x1b[2K";
pub const cursor_next_line = "\x1b[1E";
pub const hide_cursor = "\x1b[?25l";
pub const show_cursor = "\x1b[?25h";

pub const highlight_start = bold ++ magenta;
pub const highlight_end = reset;

/// returns `escape_code` in `.escape_codes` mode and an empty slice otherwise
pub fn code(mode: ColorMode, escape_code: []const u8) []const u8 {
    return switch (mode) {
        .no_color => "",
        .escape_codes => escape_code,
    };
}

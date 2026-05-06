const std = @import("std");
const ansi = @import("ansi.zig");

pub const Error = error{
    NoSpaceLeft,
};

pub fn visibleLength(input: []const u8) usize {
    var length: usize = 0;
    var index: usize = 0;

    while (index < input.len) {
        if (ansiEscapeLen(input[index..])) |escape_len| {
            index += escape_len;
            continue;
        }

        const byte_len = utf8CharLen(input[index..]);
        length += 1;
        index += byte_len;
    }

    return length;
}

pub fn sliceVisibleText(input: []const u8, visible_characters: usize, output: []u8) Error![]const u8 {
    var out_len: usize = 0;
    var seen: usize = 0;
    var index: usize = 0;

    while (index < input.len and seen < visible_characters) {
        if (ansiEscapeLen(input[index..])) |escape_len| {
            try appendBytes(output, &out_len, input[index .. index + escape_len]);
            index += escape_len;
            continue;
        }

        const byte_len = utf8CharLen(input[index..]);
        try appendBytes(output, &out_len, input[index .. index + byte_len]);
        seen += 1;
        index += byte_len;
    }

    if (index < input.len) {
        try appendBytes(output, &out_len, ansi.reset);
    }

    return output[0..out_len];
}

pub fn appendBytes(output: []u8, out_len: *usize, bytes: []const u8) Error!void {
    if (output.len - out_len.* < bytes.len) return error.NoSpaceLeft;
    @memcpy(output[out_len.* .. out_len.* + bytes.len], bytes);
    out_len.* += bytes.len;
}

pub fn ansiEscapeLen(input: []const u8) ?usize {
    if (input.len < 3 or input[0] != 0x1b or input[1] != '[') return null;

    var index: usize = 2;
    while (index < input.len and input[index] >= 0x30 and input[index] <= 0x3f) : (index += 1) {}
    while (index < input.len and input[index] >= 0x20 and input[index] <= 0x2f) : (index += 1) {}
    if (index < input.len and input[index] >= 0x40 and input[index] <= 0x7e) {
        return index + 1;
    }

    return null;
}

pub fn utf8CharLen(input: []const u8) usize {
    if (input.len == 0) return 0;
    const len = std.unicode.utf8ByteSequenceLength(input[0]) catch return 1;
    if (len > input.len) return 1;
    return len;
}

test "visibleLength counts visible characters only" {
    try std.testing.expectEqual(@as(usize, 3), visibleLength("abc"));
    try std.testing.expectEqual(@as(usize, 3), visibleLength(ansi.cyan ++ "abc" ++ ansi.reset));
    try std.testing.expectEqual(@as(usize, 2), visibleLength("界世"));
}

test "sliceVisibleText preserves ANSI escapes" {
    var out: [64]u8 = undefined;
    const input = ansi.cyan ++ "abc" ++ ansi.reset;

    try std.testing.expectEqualStrings(ansi.cyan ++ "a" ++ ansi.reset, try sliceVisibleText(input, 1, &out));
    try std.testing.expectEqualStrings(ansi.cyan ++ "ab" ++ ansi.reset, try sliceVisibleText(input, 2, &out));
}

test "sliceVisibleText handles reset boundary" {
    var out: [64]u8 = undefined;
    const input = ansi.highlight_start ++ "bold" ++ ansi.highlight_end ++ "!";

    try std.testing.expectEqualStrings(ansi.highlight_start ++ "bold" ++ ansi.reset, try sliceVisibleText(input, 4, &out));
    try std.testing.expectEqualStrings(input, try sliceVisibleText(input, 5, &out));
}

test "sliceVisibleText keeps multibyte characters whole" {
    var out: [64]u8 = undefined;
    try std.testing.expectEqualStrings("界" ++ ansi.reset, try sliceVisibleText("界世", 1, &out));
}

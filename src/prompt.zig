const std = @import("std");

pub const ReadError = error{
    InputReadFailed,
};

pub const RawModeError = error{
    RawModeUnavailable,
};

pub const Error = ReadError || RawModeError;

pub const ReadLineError = ReadError || error{
    NoSpaceLeft,
};

pub const RawMode = struct {
    fd: std.posix.fd_t,
    original: std.posix.termios,

    pub fn restore(self: RawMode) RawModeError!void {
        std.posix.tcsetattr(self.fd, .FLUSH, self.original) catch return error.RawModeUnavailable;
    }
};

pub fn enterRawModeFd(fd: std.posix.fd_t) RawModeError!RawMode {
    const original = std.posix.tcgetattr(fd) catch return error.RawModeUnavailable;
    var raw = original;
    raw.lflag.ECHO = false;
    raw.lflag.ICANON = false;
    raw.lflag.ISIG = false;
    raw.lflag.IEXTEN = false;
    raw.cc[@intFromEnum(std.posix.V.MIN)] = 1;
    raw.cc[@intFromEnum(std.posix.V.TIME)] = 0;
    std.posix.tcsetattr(fd, .FLUSH, raw) catch return error.RawModeUnavailable;
    return .{
        .fd = fd,
        .original = original,
    };
}

pub fn readLineFromFd(fd: std.posix.fd_t, buffer: []u8) ReadLineError!usize {
    var len: usize = 0;
    var overflow = false;
    while (true) {
        var byte: [1]u8 = undefined;
        const n = std.posix.read(fd, &byte) catch return error.InputReadFailed;
        if (n == 0) break;
        if (byte[0] == '\n' or byte[0] == '\r') break;
        if (len < buffer.len) {
            buffer[len] = byte[0];
            len += 1;
        } else {
            // drain the rest of a line so the next prompt doesn't read stale bytes
            overflow = true;
        }
    }
    if (overflow) return error.NoSpaceLeft;
    return len;
}

pub fn readByteFromFd(fd: std.posix.fd_t) ReadError!u8 {
    var byte: [1]u8 = undefined;
    while (true) {
        const n = std.posix.read(fd, &byte) catch return error.InputReadFailed;
        if (n != 0) break;
    }

    return byte[0];
}

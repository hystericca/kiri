const screen = @import("screen.zig");

pub const ansi = @import("ansi.zig");
pub const text = @import("text.zig");
pub const prompt = @import("prompt.zig");
pub const theme = @import("theme.zig");

pub const Caps = screen.Caps;
pub const default_caps = screen.default_caps;
pub const Error = screen.Error;
pub const InitError = screen.InitError;
pub const RenderError = screen.RenderError;
pub const ConfirmError = screen.ConfirmError;
pub const TextError = screen.TextError;
pub const ColorMode = ansi.ColorMode;
pub const ColorId = theme.ColorId;
pub const MessageStyleId = theme.MessageStyleId;
pub const Style = theme.Style;
pub const StyledText = theme.StyledText;
pub const SymbolId = theme.SymbolId;
pub const MessageView = screen.MessageView;
pub const StatusView = screen.StatusView;
pub const ScreenUpdate = screen.ScreenUpdate;
pub const PromptChoice = screen.PromptChoice;
pub const TextPrompt = screen.TextPrompt;
pub const ClearMode = screen.ClearMode;
pub const ScreenOptions = screen.ScreenOptions;

pub fn Storage(comptime caps: Caps) type {
    return screen.Storage(caps);
}

pub fn Screen(comptime caps: Caps) type {
    return screen.Screen(caps);
}

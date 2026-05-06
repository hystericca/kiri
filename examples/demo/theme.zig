const kiri = @import("kiri");
const ansi = kiri.ansi;

const Style = kiri.Style;
const ColorTable = kiri.theme.ColorTable;
const SpeakerFrame = kiri.theme.SpeakerFrame;
const Theme = kiri.theme.Theme;

const style_badge: Style = .{ .codes = &.{ .bg_cyan, .black } };
const style_divider: Style = .{ .codes = &.{.dim} };
const style_info: Style = .{ .codes = &.{.cyan} };
const style_success: Style = .{ .codes = &.{.green} };
const style_detail: Style = .{ .codes = &.{.dim} };
const style_failure: Style = .{ .codes = &.{.red} };
const style_prompt: Style = .{ .codes = &.{.cyan} };
const style_label: Style = .{ .codes = &.{ .bold, .cyan } };
const style_yellow: Style = .{ .codes = &.{.yellow} };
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

const awake_speaker: SpeakerFrame = .{ .lines = .{
    "      ／l、",
    "    （ﾟ､ ｡ ７",
    "      l  ~ヽ",
    "      じしf_,)ノ",
} };

const muted_speaker: SpeakerFrame = .{ .lines = .{
    "      ／l、",
    "    （ﾟ､ - ７",
    "      l  ~ヽ",
    "      じしf_,)ノ",
} };

const question_speaker: SpeakerFrame = .{ .lines = .{
    "      ／l、",
    "    （ﾟ､ ? ７",
    "      l  ~ヽ",
    "      じしf_,)ノ",
} };

const success_speaker: SpeakerFrame = .{ .lines = .{
    "      ／l、",
    "    （ﾟ､ ᵕ ７",
    "      l  ~ヽ",
    "      じしf_,)ノ",
} };

const speaker_frames = [_]SpeakerFrame{
    awake_speaker,
    awake_speaker,
    question_speaker,
    success_speaker,
    muted_speaker,
};

const message_styles = [_]Style{
    style_yellow,
    style_info,
    style_magenta,
    style_success,
    style_yellow,
};

pub const kiri_cat: Theme = .{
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
        .label = .{ .text = "Kiri", .style = style_label },
        .frames = speaker_frames,
        .message_styles = message_styles,
    },
};

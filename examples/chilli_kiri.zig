const std = @import("std");
const chilli = @import("chilli");
const kiri = @import("kiri");
const demo = @import("demo/kiri_poc.zig");
const demo_theme = @import("demo/theme.zig");

const App = struct {
    io: std.Io,
};

const caps = kiri.Caps{
    .max_logs = 8,
    .max_log_bytes = 512,
    .max_message_bytes = 1024,
    .max_input_bytes = 512,
    .max_render_bytes = 8192,
};

pub fn main(init: std.process.Init) anyerror!void {
    var debug_allocator: std.heap.DebugAllocator(.{}) = .init;
    defer _ = debug_allocator.deinit();
    const allocator = debug_allocator.allocator();

    var app: App = .{ .io = init.io };

    var root = try chilli.Command.init(allocator, .{
        .name = "kiri-chilli",
        .description = "kiri example using chilli to parse args",
        .version = "0.0.0",
        .exec = rootExec,
    });
    defer root.deinit();

    var plan = try chilli.Command.init(allocator, .{
        .name = "plan",
        .description = "test",
        .exec = planExec,
    });
    try root.addSubcommand(plan);

    try plan.addPositional(.{
        .name = "folder",
        .description = "fuhlder",
        .default_value = .{ .String = "~/Music/unsorted" },
    });
    try plan.addFlag(.{
        .name = "yes",
        .description = "skuh the cuh",
        .shortcut = 'y',
        .type = .Bool,
        .default_value = .{ .Bool = false },
    });

    try root.run(init.minimal.args, &app);
}

fn rootExec(ctx: chilli.CommandContext) anyerror!void {
    const app = ctx.getContextData(App).?;

    var stdout_buffer: [4096]u8 = undefined;
    var stdout_file_writer: std.Io.File.Writer = .initStreaming(.stdout(), app.io, &stdout_buffer);
    defer stdout_file_writer.flush() catch {};
    const stdout = &stdout_file_writer.interface;

    var storage: kiri.Storage(caps) = .{};
    var screen = try kiri.Screen(caps).init(stdout, &storage, .{
        .theme = &demo_theme.kiri_cat,
        .clear_mode = .screen,
    });
    var stopped = false;
    defer if (!stopped) screen.stop() catch {};

    try screen.start();
    try demo.intro(app.io, &screen);
    try screen.log(.info, "placeholder example :D", .{});
    try screen.log(.detail, "try: zig build run-example -- plan ~/Music/ --yes", .{});
    try screen.log(.detail, "demo help: zig build run-example -- --help", .{});

    try screen.stop();
    stopped = true;
}

fn planExec(ctx: chilli.CommandContext) anyerror!void {
    const app = ctx.getContextData(App).?;
    const folder = try ctx.getArg("folder", []const u8);
    const skip_confirm = try ctx.getFlag("yes", bool);

    var stdout_buffer: [4096]u8 = undefined;
    var stdout_file_writer: std.Io.File.Writer = .initStreaming(.stdout(), app.io, &stdout_buffer);
    const stdout = &stdout_file_writer.interface;

    var storage: kiri.Storage(caps) = .{};
    var screen = try kiri.Screen(caps).init(stdout, &storage, .{
        .theme = &demo_theme.kiri_cat,
        .clear_mode = .screen,
    });
    var stopped = false;
    defer if (!stopped) screen.stop() catch {};

    try screen.start();
    try demo.intro(app.io, &screen);
    try demo.showPlan(&screen, folder);

    try demo.runPhase(app.io, &screen, .{
        .label = "sniffed release folders",
        .chatter = demo.default_boring_chatter,
        .duration_ms = 2600,
        .message_style = demo.Styles.working,
        .reveal = demo.smooth_reveal,
    });

    const fake_releases = [_][]const u8{
        "~/Music/unsorted/Ichiko Aoba - qp",
        "~/Music/unsorted/Nala Sinephro - Space 1.8",
        "~/Music/unsorted/ゆらゆら帝国 - 空洞です",
    };
    try demo.showReleaseDirectories(&screen, &fake_releases);

    const proceed = if (skip_confirm)
        true
    else
        screen.confirm(
            "Use this folder plan?",
            true,
            &.{
                "This demo does not scan metadata",
                "Maybe this will work at some point",
            },
        ) catch |err| switch (err) {
            error.Cancelled => return,
            else => return err,
        };

    if (proceed) {
        try demo.revealMessage(app.io, &screen, .{
            .text = "woa the Zig shell has " ++ kiri.ansi.highlight_start ++ "whiskers" ++ kiri.ansi.highlight_end ++ ".",
            .style = demo.Styles.success,
            .reveal = demo.smooth_reveal,
        });
    } else {
        try demo.revealMessage(app.io, &screen, .{
            .text = "all good. we can keep the " ++ kiri.ansi.highlight_start ++ "UI layer" ++ kiri.ansi.highlight_end ++ " tiny.",
            .style = demo.Styles.question,
            .reveal = demo.smooth_reveal,
        });
    }

    try screen.stop();
    stopped = true;
}

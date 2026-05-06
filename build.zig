const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const kiri = b.addModule("kiri", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    const lib = b.addLibrary(.{
        .linkage = .static,
        .name = "kiri",
        .root_module = kiri,
    });

    const install_docs = b.addInstallDirectory(.{
        .source_dir = lib.getEmittedDocs(),
        .install_dir = .prefix,
        .install_subdir = "docs",
    });

    const docs_step = b.step("docs", "Build and install the Kiri API reference docs");
    docs_step.dependOn(&install_docs.step);

    const module_tests = b.addTest(.{
        .root_module = kiri,
    });

    const check_step = b.step("check", "Compile the Kiri library tests");
    check_step.dependOn(&module_tests.step);

    const run_module_tests = b.addRunArtifact(module_tests);
    const test_step = b.step("test", "Run Kiri library tests");
    test_step.dependOn(&run_module_tests.step);

    b.default_step.dependOn(&module_tests.step);

    const chilli_root = b.option(
        []const u8,
        "chilli-root",
        "Path to a local Chilli checkout for the example",
    ) orelse "../chilli";
    const chilli_source = b.pathResolve(&.{ b.build_root.path orelse ".", chilli_root, "src/lib.zig" });
    const chilli = b.createModule(.{
        .root_source_file = .{ .cwd_relative = chilli_source },
        .target = target,
        .optimize = optimize,
    });

    const example = b.addExecutable(.{
        .name = "kiri-chilli",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/chilli_kiri.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "kiri", .module = kiri },
                .{ .name = "chilli", .module = chilli },
            },
        }),
    });

    const example_step = b.step("example", "Build the Chilli + Kiri example");
    example_step.dependOn(&example.step);

    const run_example = b.addRunArtifact(example);
    if (b.args) |args| run_example.addArgs(args);

    const run_example_step = b.step("run-example", "Run the Chilli + Kiri example");
    run_example_step.dependOn(&run_example.step);
}

const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const ctrlc = b.addModule("ctrlc", .{
        .root_source_file = b.path("ctrlc.zig"),
        .target = target,
        .optimize = optimize,
    });

    const examples = .{
        "hello",
    };

    inline for (examples) |name| {
        const path = b.fmt("examples/{s}.zig", .{name});
        const exe = b.addExecutable(.{
            .name = name,
            .root_module = b.createModule(.{
                .root_source_file = b.path(path),
                .target = target,
                .optimize = optimize,
                .imports = &.{
                    .{ .name = "ctrlc", .module = ctrlc },
                },
            }),
        });

        b.installArtifact(exe);

        const build_step = b.step(
            b.fmt("build-{s}", .{name}),
            b.fmt("Build {s} example", .{name}),
        );

        build_step.dependOn(&exe.step);

        const run = b.addRunArtifact(exe);
        const run_step = b.step(
            b.fmt("run-{s}", .{name}),
            b.fmt("Run {s} example", .{name}),
        );

        run_step.dependOn(&run.step);
    }
}

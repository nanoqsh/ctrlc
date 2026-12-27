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
        "concurrency",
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

        const make = b.addInstallArtifact(exe, .{});
        const make_step = b.step(
            b.fmt("make-{s}", .{name}),
            b.fmt("Make {s} example", .{name}),
        );

        make_step.dependOn(&make.step);
    }
}

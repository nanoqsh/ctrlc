const std = @import("std");

pub fn build(b: *std.Build) void {
    _ = b.addModule("ctrlc", .{
        .root_source_file = b.path("ctrlc.zig"),
    });
}

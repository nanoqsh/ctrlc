const std = @import("std");
const Io = std.Io;

const ctrlc = @import("ctrlc");

pub fn main(init: std.process.Init) !void {
    const io = init.io;

    const signal: ctrlc.Signal = try .init();
    defer signal.deinit(io);

    try Io.File.stdout().writeStreamingAll(io, "waiting for a signal..\n");
    try signal.wait(io);
    try Io.File.stdout().writeStreamingAll(io, "signal received\n");
}

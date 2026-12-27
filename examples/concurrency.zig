const std = @import("std");
const Io = std.Io;

const ctrlc = @import("ctrlc");

const Out = union(enum) {
    read_task,
    wait_task: ctrlc.Error,
};

pub fn main(init: std.process.Init) !void {
    const io = init.io;

    var out: [2]Out = undefined;
    var select: Io.Select(Out) = .init(io, &out);
    defer while (select.cancel()) |task| switch (task) {
        .read_task => {},
        .wait_task => |e| printError(io, e),
    };

    try select.concurrent(.read_task, readLine, .{io});
    try select.concurrent(.wait_task, waitCtrlC, .{io});

    switch (try select.await()) {
        .read_task => {},
        .wait_task => |e| printError(io, e),
    }
}

fn waitCtrlC(io: Io) ctrlc.Error {
    const signal: ctrlc.Signal = try .init();
    defer signal.deinit(io);

    while (true) {
        try signal.wait(io);
        Io.File.stdout().writeStreamingAll(io, "signal received\n") catch {};
    }
}

fn printError(io: Io, e: ctrlc.Error) void {
    switch (e) {
        ctrlc.Error.Canceled => Io.File.stdout().writeStreamingAll(io, "canceled\n") catch {},
        ctrlc.Error.Internal => Io.File.stdout().writeStreamingAll(io, "internal error\n") catch {},
    }
}

fn readLine(io: Io) void {
    Io.File.stdout().writeStreamingAll(io, "press enter to exit..\n") catch {};

    var buffer: [1024]u8 = undefined;
    var stdin_reader = Io.File.stdin().reader(io, &buffer);
    const reader = &stdin_reader.interface;
    while (reader.takeDelimiterExclusive('\n')) |_| {
        break;
    } else |e| {
        switch (e) {
            error.ReadFailed => Io.File.stdout().writeStreamingAll(io, "read failed\n") catch {},
            error.StreamTooLong => Io.File.stdout().writeStreamingAll(io, "too long line\n") catch {},
            else => {},
        }
    }
}

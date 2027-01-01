const std = @import("std");
const builtin = @import("builtin");
const posix = std.posix;
const system = if (builtin.target.os.tag == .linux) std.os.linux else std.posix.system;
const Io = std.Io;

const ctrlc = @import("ctrlc.zig");
const Error = ctrlc.Error;
const Internal = ctrlc.Internal;

pub const Signal = struct {
    const Self = @This();

    var write_mu: std.atomic.Mutex = .locked;
    var write: posix.fd_t = undefined;

    file: std.Io.File,
    prev_actions: [track_signals.len]posix.Sigaction,

    const track_signals: [2]posix.SIG = .{
        .INT,
        .TERM,
    };

    pub fn init() Internal!Self {
        const fds = try pipe();

        {
            while (write_mu.tryLock()) {}
            defer write_mu.unlock();
            write = fds[1];
        }

        const action: posix.Sigaction = .{
            .handler = .{ .handler = handler },
            .mask = posix.sigemptyset(),
            .flags = 0,
        };

        var prev_actions: [track_signals.len]posix.Sigaction = undefined;
        inline for (track_signals, &prev_actions) |sig, *prev| posix.sigaction(sig, &action, prev);

        const file: Io.File = .{
            .handle = fds[0],
            .flags = .{ .nonblocking = false },
        };

        return .{
            .file = file,
            .prev_actions = prev_actions,
        };
    }

    pub fn deinit(self: Self, io: Io) void {
        inline for (track_signals, &self.prev_actions) |sig, *prev| posix.sigaction(sig, prev, null);

        const fd = read: {
            while (write_mu.tryLock()) {}
            defer write_mu.unlock();
            break :read write;
        };

        _ = system.close(fd);
        self.file.close(io);
    }

    pub fn wait(self: *const Self, io: Io) Error!void {
        const size: usize = @sizeOf(u32);
        var bytes: [size]u8 = undefined;

        var read: usize = 0;
        while (read < size) {
            const buffer = bytes[read..];
            read += self.file.readStreaming(io, &.{buffer}) catch |e| switch (e) {
                error.Canceled => return Error.Canceled,
                error.EndOfStream => {
                    // Pipe was prematurely closed
                    return Error.Internal;
                },
                else => return Error.Internal,
            };
        }

        const signo = std.mem.readInt(u32, &bytes, .little);

        var ok = false;
        inline for (track_signals) |sig| ok |= signo == @backingInt(sig);
        if (!ok) return Error.Internal;
    }
};

fn handler(sig: posix.SIG) callconv(.c) void {
    const size: usize = @sizeOf(u32);
    var bytes: [size]u8 = undefined;
    std.mem.writeInt(u32, &bytes, @backingInt(sig), .little);

    var written: usize = 0;
    while (written < size) {
        const n = system.write(Signal.write, &bytes, size);
        if (n < 0) return;
        written += @intCast(n);
    }
}

fn pipe() Internal![2]posix.fd_t {
    var fds: [2]posix.fd_t = undefined;
    const code = system.pipe(&fds);
    if (code != 0) return Internal.Internal;

    errdefer {
        _ = system.close(fds[0]);
        _ = system.close(fds[1]);
    }

    for (&fds) |fd| {
        const flags: c_int = system.FD_CLOEXEC;
        if (system.fcntl(fd, system.F.SETFD, flags) == -1) return Internal.Internal;
    }

    return fds;
}

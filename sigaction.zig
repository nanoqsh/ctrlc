const std = @import("std");
const posix = std.posix;
const linux = std.os.linux;
const Io = std.Io;

const ctrlc = @import("ctrlc.zig");
const Error = ctrlc.Error;
const Internal = ctrlc.Internal;

pub const Signal = struct {
    const Self = @This();

    var write_mu: std.atomic.Mutex = .locked;
    var write: posix.fd_t = undefined;

    file: std.Io.File,

    const track_signals: [2]posix.SIG = .{
        .INT,
        .TERM,
    };

    pub fn init() Internal!Self {
        const fds = try pipe2();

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

        inline for (track_signals) |sig| posix.sigaction(sig, &action, null);

        const file: Io.File = .{
            .handle = fds[0],
            .flags = .{ .nonblocking = true },
        };

        return .{ .file = file };
    }

    pub fn deinit(self: Self, io: Io) void {
        const fd = read: {
            while (write_mu.tryLock()) {}
            defer write_mu.unlock();
            break :read write;
        };

        _ = linux.close(fd);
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
                    if (read == size) break;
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
        const n = linux.write(Signal.write, &bytes, size);
        if (n < 0) return;
        written += n;
    }
}

fn pipe2() Internal![2]posix.fd_t {
    var fds: [2]posix.fd_t = undefined;
    const code = linux.pipe2(&fds, .{ .CLOEXEC = true });
    return if (code == 0) fds else Internal.Internal;
}

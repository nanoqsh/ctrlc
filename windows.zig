const std = @import("std");
const windows = std.os.windows;
const Io = std.Io;

const ctrlc = @import("ctrlc.zig");
const Error = ctrlc.Error;
const Internal = ctrlc.Internal;

pub const Signal = struct {
    const Self = @This();

    var write_mu: std.atomic.Mutex = .locked;
    var write: windows.HANDLE = undefined;

    file: std.Io.File,

    pub fn init() Internal!Self {
        var read_handle: windows.HANDLE = undefined;
        var write_handle: windows.HANDLE = undefined;

        if (CreatePipe(&read_handle, &write_handle, null, 0) == windows.BOOL.FALSE) return Internal.Internal;

        errdefer {
            _ = CloseHandle(read_handle);
            _ = CloseHandle(write_handle);
        }

        {
            while (write_mu.tryLock()) {}
            defer write_mu.unlock();
            write = write_handle;
        }

        if (SetConsoleCtrlHandler(&handler, windows.BOOL.TRUE) == windows.BOOL.FALSE) return Internal.Internal;

        const file: Io.File = .{
            .handle = read_handle,
            .flags = .{ .nonblocking = false },
        };

        return .{ .file = file };
    }

    pub fn deinit(self: Self, io: Io) void {
        _ = SetConsoleCtrlHandler(&handler, windows.BOOL.FALSE);

        const fh = read: {
            while (write_mu.tryLock()) {}
            defer write_mu.unlock();
            break :read write;
        };

        _ = CloseHandle(fh);
        self.file.close(io);
    }

    pub fn wait(self: *const Self, io: Io) Error!void {
        var buffer: [1]u8 = undefined;

        while (true) {
            const n = self.file.readStreaming(io, &.{&buffer}) catch |e| switch (e) {
                error.Canceled => return Error.Canceled,
                error.EndOfStream => {
                    // Pipe was prematurely closed
                    return Error.Internal;
                },
                else => return Error.Internal,
            };

            if (n == 1) return;
        }
    }
};

extern "kernel32" fn CreatePipe(
    read: *windows.HANDLE,
    write: *windows.HANDLE,
    attrs: ?*anyopaque,
    size: windows.DWORD,
) callconv(.winapi) windows.BOOL;

extern "kernel32" fn WriteFile(
    file: windows.HANDLE,
    buffer: [*]const u8,
    bytes: windows.DWORD,
    written: *windows.DWORD,
    overlapped: ?*anyopaque,
) callconv(.winapi) windows.BOOL;

extern "kernel32" fn CloseHandle(
    handle: windows.HANDLE,
) callconv(.winapi) windows.BOOL;

extern "kernel32" fn SetConsoleCtrlHandler(
    handler: ?*const fn (windows.DWORD) callconv(.winapi) windows.BOOL,
    add: windows.BOOL,
) callconv(.winapi) windows.BOOL;

fn handler(event: windows.DWORD) callconv(.winapi) windows.BOOL {
    const ctrlc_event: windows.DWORD = 0;
    if (event != ctrlc_event) return windows.BOOL.FALSE;

    const buffer: [1]u8 = .{1};
    var written: windows.DWORD = 0;

    _ = WriteFile(
        Signal.write,
        &buffer,
        buffer.len,
        &written,
        null,
    );

    return windows.BOOL.TRUE;
}

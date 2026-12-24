const std = @import("std");
const Io = std.Io;

pub const Internal = error{Internal};
pub const Error = Io.Cancelable || Internal;

pub const Signal = struct {
    const Self = @This();
    const Impl = @import("sigaction.zig").Signal;

    impl: Impl,

    pub fn init() Internal!Self {
        return .{ .impl = try .init() };
    }

    pub fn deinit(self: Self, io: Io) void {
        self.impl.deinit(io);
    }

    pub fn wait(self: *const Self, io: Io) Error!void {
        return self.impl.wait(io);
    }
};

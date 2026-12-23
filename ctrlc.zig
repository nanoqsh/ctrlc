const std = @import("std");
const Io = std.Io;

pub const Internal = error{Internal};
pub const Error = Io.Cancelable || Internal;

pub const Signal = @import("sigaction.zig").Signal;

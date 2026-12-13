const std = @import("std");
const pg = @import("pgzx_pgsys");

const err = @import("../err.zig");
const datum = @import("../datum.zig");

/// Index function argument type.
pub fn Arg(comptime T: type, comptime argNum: u32) type {
    return struct {
        const Self = @This();

        /// Reads the argument from the PostgreSQL function call information.
        pub inline fn read(fcinfo: pg.FunctionCallInfo) !T {
            return readArg(T, fcinfo, argNum);
        }

        /// Returns the type of the argument.
        pub inline fn getType() type {
            return ArgType(T);
        }
    };
}

/// The type of a function argument.
pub fn ArgType(comptime T: type) type {
    return struct {
        const Self = @This();

        /// Computes the indexed type of a function argument.
        pub inline fn getForIndex(self: Self, argNum: u32) type {
            _ = self;
            return Arg(T, argNum);
        }

        pub inline fn isCallInfo() bool {
            return T == pg.FunctionCallInfo;
        }

        pub inline fn consumesArgument() bool {
            return !Self.isCallInfo();
        }

        /// Reads the indexed function argument.
        pub inline fn read(fcinfo: pg.FunctionCallInfo, argNum: u32) !T {
            return readArg(T, fcinfo, argNum);
        }
    };
}

/// PostgreSQL passes these pointers through arguments of type `internal`.
/// They are borrowed from the caller for the duration of the call.
fn isInternalPointer(comptime T: type) bool {
    return T == pg.SortSupport or T == pg.StringInfo;
}

/// Reads a PostgreSQL function call argument as a given type.
fn readArg(comptime T: type, fcinfo: pg.FunctionCallInfo, argNum: u32) !T {
    if (T == pg.FunctionCallInfo) {
        return fcinfo;
    }
    const ndatum = try mustGetArgNullable(fcinfo, argNum);
    const Value = switch (@typeInfo(T)) {
        .optional => |opt| opt.child,
        else => T,
    };
    if (comptime isInternalPointer(Value)) {
        if (fcinfo.*.flinfo != null) {
            const oid = pg.get_fn_expr_argtype(fcinfo.*.flinfo, @intCast(argNum));
            if (oid != 0 and oid != pg.INTERNALOID) return error.ExpectedInternalArgument;
        }
        if (ndatum.isnull) {
            if (Value != T) return null;
            return error.ArgumentIsNull;
        }
        if (ndatum.value == 0) return error.ArgumentIsNull;
        return @as(Value, @ptrFromInt(ndatum.value));
    }
    const converter = comptime datum.findConv(T);
    const oid = try err.wrap(pg.get_fn_expr_argtype, .{ fcinfo.*.flinfo, @as(c_int, @intCast(argNum)) });
    return converter.fromNullableDatumWithOID(ndatum, oid);
}

pub inline fn mustGetArgNullable(fcinfo: pg.FunctionCallInfo, argNum: u32) !pg.NullableDatum {
    if (fcinfo == null or argNum >= @as(u32, @intCast(@max(fcinfo.*.nargs, 0)))) {
        return error.NotEnoughArguments;
    }
    return fcinfo.*.args()[argNum];
}

pub inline fn mustGetArgDatum(fcinfo: pg.FunctionCallInfo, argNum: u32) !pg.Datum {
    const arg = try mustGetArgNullable(fcinfo, argNum);
    if (arg.isnull) return error.ArgumentIsNull;
    return arg.value;
}

pub inline fn getArgDatum(fcinfo: pg.FunctionCallInfo, argNum: u32) pg.Datum {
    return fcinfo.*.args()[argNum].value;
}

pub inline fn isNullArg(fcinfo: pg.FunctionCallInfo, argNum: u32) bool {
    return fcinfo.*.args()[argNum].isnull;
}

pub const TestSuite_Args = struct {
    pub fn testInternalArguments() !void {
        var storage: [@sizeOf(pg.FunctionCallInfoBaseData) + 2 * @sizeOf(pg.NullableDatum)]u8 align(@alignOf(pg.FunctionCallInfoBaseData)) = undefined;
        const info: *pg.FunctionCallInfoBaseData = @ptrCast(&storage);
        info.* = std.mem.zeroes(pg.FunctionCallInfoBaseData);
        info.nargs = 2;

        var sort = std.mem.zeroes(pg.SortSupportData);
        var output = std.mem.zeroes(pg.StringInfoData);
        info.args()[0] = .{ .value = @intFromPtr(&sort), .isnull = false };
        info.args()[1] = .{ .value = @intFromPtr(&output), .isnull = false };

        try std.testing.expectEqual(@as(pg.FunctionCallInfo, info), try Arg(pg.FunctionCallInfo, 99).read(info));
        try std.testing.expect(!ArgType(pg.FunctionCallInfo).consumesArgument());
        try std.testing.expectEqual(@as(pg.SortSupport, &sort), try Arg(pg.SortSupport, 0).read(info));
        try std.testing.expectEqual(@as(pg.StringInfo, &output), try Arg(pg.StringInfo, 1).read(info));
        _ = @import("../fmgr.zig").pgCall(@src(), applyInternalArguments, info);
        try std.testing.expect(sort.ssup_reverse);
        try std.testing.expectEqual(2, output.len);
        try std.testing.expectError(error.NotEnoughArguments, Arg(pg.StringInfo, 2).read(info));
        try std.testing.expectError(error.NotEnoughArguments, mustGetArgDatum(info, 2));

        info.args()[1] = .{ .value = 0, .isnull = true };
        try std.testing.expectEqual(@as(?pg.StringInfo, null), try Arg(?pg.StringInfo, 1).read(info));
        try std.testing.expectError(error.ArgumentIsNull, Arg(pg.StringInfo, 1).read(info));
        info.args()[1].isnull = false;
        try std.testing.expectError(error.ArgumentIsNull, Arg(pg.StringInfo, 1).read(info));
    }

    fn applyInternalArguments(info: pg.FunctionCallInfo, sort: pg.SortSupport, output: ?pg.StringInfo) void {
        sort.*.ssup_reverse = true;
        output.?.*.len = info.*.nargs;
    }
};

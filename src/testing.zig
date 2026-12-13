const std = @import("std");
const pgzx = @import("pgzx.zig");

pub const panic = pgzx.PostgresPanic;

// Re-enter the exported wrapper to test nesting through PostgreSQL's fmgr.
extern fn panic_probe(fcinfo: pgzx.pg.FunctionCallInfo) pgzx.pg.Datum;

fn panicProbe(index: i32) i32 {
    @setRuntimeSafety(true);
    if (index == -2 or index == -3) {
        const pg = pgzx.pg;
        const inner: i32 = if (index == -2) 0 else -1;
        _ = pg.DirectFunctionCall1Coll(&panic_probe, pg.InvalidOid, pg.Int32GetDatum(inner));
        if (index == -3) return 0;
        @panic("outer frame restored");
    }
    if (index == -1) @panic("private panic text");
    const values = [_]i32{ 41, 42 };
    return values[@intCast(index)];
}

const PQTests = struct {
    pub fn testQueryParameterEncoding() !void {
        const allocator = pgzx.mem.PGCurrentContextAllocator;
        var buffer: std.ArrayList(u8) = .empty;
        defer buffer.deinit(allocator);

        const params = try pgzx.pq.buildParams(allocator, &buffer, .{
            @as(i32, -17), @as(f64, 2.5), @as(?i16, null), @as([]const u8, "hi"),
        });
        defer allocator.free(params.types.?);
        defer allocator.free(params.values);

        try std.testing.expectEqualSlices(pgzx.pg.Oid, &.{ pgzx.pg.INT4OID, pgzx.pg.FLOAT8OID, pgzx.pg.INT2OID, pgzx.pg.TEXTOID }, params.types.?);
        try std.testing.expectEqual(@as(i32, -17), try pgzx.pq.conv.find(i32).parse(std.mem.span(params.values[0])));
        try std.testing.expectEqual(@as(f64, 2.5), try pgzx.pq.conv.find(f64).parse(std.mem.span(params.values[1])));
        try std.testing.expect(params.values[2] == null);
        try std.testing.expectEqualStrings("hi", std.mem.span(params.values[3]));
    }
};

comptime {
    pgzx.PG_MODULE_MAGIC();
    pgzx.PG_FUNCTION_V1("panic_probe", panicProbe);

    pgzx.testing.registerTests(
        @import("build_options").testfn,
        .{
            pgzx.collections.list.TestSuite_PointerList,
            pgzx.collections.slist.TestSuite_SList,
            pgzx.collections.dlist.TestSuite_DList,
            pgzx.collections.htab.TestSuite_HTab,
            pgzx.fmgr.args.TestSuite_Args,
            PQTests,

            pgzx.meta.TestSuite_Meta,
            pgzx.mem.TestSuite_Mem,
            pgzx.node.TestSuite_Node,
        },
    );
}

const pgzx = @import("pgzx");
const pg = pgzx.pg;

comptime {
    pgzx.PG_MODULE_MAGIC();
    pgzx.PG_FUNCTION_V1("reverse_int4_used", used);
    pgzx.PG_FUNCTION_V1("reverse_int4_cmp", compare);
    pgzx.PG_FUNCTION_V1("reverse_int4_sort", setup);
}

// Avoid subtraction, which can overflow for the extremes of int4.
fn compare(a: i32, b: i32) i32 {
    return if (a > b) -1 else if (a < b) 1 else 0;
}

fn setup(support: pg.SortSupport) void {
    // The server owns the descriptor. Only the callback survives this call.
    support.*.comparator = compareDatums;
}

fn compareDatums(a: pg.Datum, b: pg.Datum, _: pg.SortSupport) callconv(.c) c_int {
    compared = true;
    return compare(pg.DatumGetInt32(a), pg.DatumGetInt32(b));
}

// Backend-local instrumentation for the regression test.
var compared = false;

fn used() bool {
    return compared;
}

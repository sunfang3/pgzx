# B-tree sort support in Zig

This example orders signed 32-bit integers from largest to smallest.
PostgreSQL already supports descending indexes. The example shows how to
supply a custom comparator when developing an operator class.

## How the callbacks work

The [SQL definition](extension/sort_support--0.1.sql) reverses the B-tree
strategy operators. Strategy 1 uses `>` because larger integers come first.
Support function 1 compares two integers during index operations. Support
function 2 lets PostgreSQL install a faster callback when it sorts index keys.

In [main.zig](src/main.zig), pgzx converts the SQL `internal` argument to a
borrowed `pg.SortSupport`. The setup function writes the callback into the
server's descriptor. It never retains that pointer. PostgreSQL then calls
`compareDatums` directly through the C ABI. Both paths use the same comparison
and avoid overflowing subtraction at the limits of the integer range.

## Try it

Start a [disposable development server](../../guide/development.md), then run
these commands from this example directory.

```sh
zig build -p "$PG_HOME"
zig build pg_regress -p "$PG_HOME"
```

To explore the extension in a separate test database, run these statements
as a database administrator.

```sql
CREATE EXTENSION sort_support;
CREATE TEMP TABLE sample (n integer);
INSERT INTO sample VALUES (3), (-1), (7);
CREATE INDEX ON sample (n reverse_int4_ops);
SELECT reverse_int4_used();  -- true in the session that built the index
SELECT reverse_int4_cmp(7, 3);  -- -1 because 7 precedes 3
```

The backend-local flag exposed by `reverse_int4_used()` is test instrumentation.
The [regression test](sql/sort_support.sql) checks that the sort callback ran,
then exercises range lookup, integer limits and duplicate rejection.

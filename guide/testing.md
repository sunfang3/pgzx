# Testing your extension

Run tests against a disposable cluster. The regression runner recreates a test
database and the unit runner replaces the SQL function `run_tests`. Follow
[local setup](development.md) to start PostgreSQL first. On x86-64 Debian or
Ubuntu with server, client and development packages installed, run
`ruby ci/postgres.rb 18` from the repository root to test a private copy of
PostgreSQL 18. Substitute 16 or 17 to test those versions.

pgzx provides two types of automatic tests: pg_regress tests and unit tests. The [pg_regress tests](https://www.postgresql.org/docs/current/regress.html) work similar with the way they work for C extensions. You provide inputs in a `sql` folder and expected outputs in the `expected` folder, and then you can run them like this:

```sh
zig build pg_regress -p "$PG_HOME"
```

Under the hood, this calls the `pg_regress` tool from the Postgres build.

For unit tests, we would like to run tests in a Postgres instance, so that the unit tests compile in the same environment as the tested code, and so that the tests can call Postgres APIs. In order to do this, pgzx registers a custom `run_tests` function via the Function manager. This function can be called from SQL (`SELECT run_tests();`) and it will run the unit tests.

A test suite is a Zig struct for which each function whose name starts with `test` is a unit test. To register a test suite, you would typically do something like this:

```zig
comptime {
    pgzx.testing.registerTests(@import("build_options").testfn, .{Tests});
}
```

The `build_options.testfn` options should be defined via `build.zig`. For an example on how to do that, check out the `char_count_zig` or the `pgaudit_zig` sample extensions.

Note that you can only call the `pgzx.testing.registerTests` function once per extension. If your extension has multiple modules/files, you should call it like this:

```zig
 comptime {
    pgzx.testing.registerTests(@import("build_options").testfn, .{
         @import("module1.zig").Tests,
         @import("module2.zig").Tests,
    });
}
```

To run the unit tests, provided that you are using our sample `build.zig`, you can run:

```sh
zig build unit -p $PG_HOME
```

Behind the scenes, this builds the extension with the `testfn` build option set to `true`, deploys it in the Postgres instance, and then calls `SELECT run_tests();` to run the tests.

## Panic containment

The [test extension](../src/testing.zig) opts into
[panic containment](extensions.md#experimental-panic-containment).
Run `ruby ci/postgres.rb 18` to exercise it on a temporary cluster. On an
already isolated development server, run `zig build panic-test -p "$PG_HOME"`
from the repository root. This intentionally triggers panics and could crash
the server if containment fails. Never use a shared or production cluster.

The [SQL test](../src/testing/panic.sql) expects two errors before rollback,
then checks the backend PID, transaction state and subsequent calls. It also
exercises repeated panics, nested function calls and subtransaction rollback.
The probe forces runtime safety checks even when optimization disables them
elsewhere in the extension.

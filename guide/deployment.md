# Deploy a PostgreSQL extension

Build a separate package for each PostgreSQL major version, operating system,
architecture and ABI. Use a builder with matching server development headers,
libpq development files and Zig 0.17.1. A container based on the production
image is a convenient builder. Only the final artifacts and runtime libraries
need to reach the server. Confirm that the hosting provider permits custom
native extensions.

## Stage a release

This example uses PostgreSQL 18 on Debian or Ubuntu. Start at the repository
root. Substitute the target installation's `pg_config` and use a fresh staging
directory for each release.

```sh
cd examples/char_count_zig
export PG_CONFIG=/usr/lib/postgresql/18/bin/pg_config
"$PG_CONFIG" --version
"$PG_CONFIG" --pkglibdir
"$PG_CONFIG" --sharedir
zig build -Doptimize=safe -Dcpu=baseline -Dpg-install-root=/usr -p ./stage
```

`safe` retains runtime safety checks. Use `fast` only after testing the
performance and safety tradeoffs. The baseline CPU target avoids depending on
features specific to the build host. Keep tests and test libraries out of the
package.

Choose `-Dpg-install-root` as a common parent of the library and share paths.
The build preserves their relative paths under `-p`. For a PostgreSQL prefix of
`/opt/pgsql`, set the root to that prefix and install the contents of the stage
under `/opt/pgsql`. For the example above, the package maps these files under
`/usr`.

| File relative to stage | Purpose |
| --- | --- |
| `lib/postgresql/18/lib/char_count_zig.so` | Native library |
| `share/postgresql/18/extension/char_count_zig.control` | Extension metadata |
| `share/postgresql/18/extension/char_count_zig--0.1.sql` | Initial schema |

## Install and verify

Package the staged tree with your OS package manager or copy it into the
server image. For example, in a multi-stage Docker build with the stage at
`/build/stage`, use `COPY --from=builder /build/stage/ /usr/`.
Keep the files owned by the installation administrator and readable by
PostgreSQL. Deploy the same package to all potential failover nodes. Check
library dependencies on a staging server with `ldd` on Linux.

Connect to each target database with a role authorized to install the
extension. Verify the server major version and available package before
creating the extension. Run the smoke test in a fresh session.

```sql
SHOW server_version;
SELECT default_version, installed_version
FROM pg_available_extensions WHERE name = 'char_count_zig';
CREATE EXTENSION char_count_zig;
SELECT char_count_zig('hello', 'l');  -- expect 2
```

If the extension is missing, compare the server's share directory with the
control file destination. If loading fails, check the library path, architecture,
dependencies and PostgreSQL major version.

## Upgrade and roll back

1. Back up the database and retain the previous package. Rehearse both the
   upgrade and recovery on a restored copy. Record installed versions in each
   database.
2. Ship an upgrade script for each supported transition alongside the new
   control file and library. See [ordered SQL assembly](../examples/sqlfns/README.md).
   Confirm that `pg_extension_update_paths('char_count_zig')` lists a path to
   the intended release.
3. Drain existing sessions before replacing a loaded library. Use atomic file
   replacement and restart PostgreSQL for preloaded extensions. Reconnect so
   clients load the new code.
4. For a hypothetical 0.2 release, run
   `ALTER EXTENSION char_count_zig UPDATE TO '0.2';` in each database.
   Verify the installed version and rerun the smoke test.
5. If recovery is needed, use a tested reverse migration with compatible
   binaries or restore the database and matching package together. Replacing
   a library alone leaves catalog changes in place. Avoid dropping an extension
   as a rollback strategy because dependent objects and data may be lost.

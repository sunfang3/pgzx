# sqlfns - Sample extension showing how to create function that can be called from Postgres

## Assemble SQL during the build

`build.zig` passes `sql/functions.sql` and `sql/modules.sql` to
`proj.installSql` in execution order. The build installs the combined
`sqlfns--0.1.sql` next to the control file. End each statement with a
semicolon. The assembler inserts a newline and numbered comment between
fragments and preserves SQL text, including dollar quotes.

For an upgrade, add another step with the previous version and only the
changes required by existing installations. For example, when the project
version reaches 0.2, this generates `sqlfns--0.1--0.2.sql`:

```zig
steps.install.dependOn(&proj.installSql(.{
    .from = .{ .major = 0, .minor = 1 },
    .sources = &.{b.path("sql/upgrade.sql")},
}).step);
```

Use `.to` to override the project version. Keep source fragments outside
`extension/` and give each output file a single producer. Projects with
complete SQL files in `extension/` can continue using `installExtensionDir` alone.

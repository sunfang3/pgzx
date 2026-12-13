# Create an extension

Use a checkout of pgzx that supports Zig 0.17.1. For a first build, copy
the [template](../nix/templates/init/) into a sibling directory. From the
pgzx repository root run the following commands.

```sh
cp -R nix/templates/init ../my_extension
cd ../my_extension
```

In `build.zig.zon`, set the dependencies field to point to your checkout.
Adjust the directory name if your checkout has a different name.

```zig
.dependencies = .{
    .pgzx = .{ .path = "../pgzx" },
},
```

If using Nix, also set `inputs.pgzx.url` in the template's `flake.nix` to
`"path:/absolute/path/to/pgzx"`. Follow the [template instructions](../nix/templates/init/README.md)
to start the development server. Skip the fetch step when using a path dependency.
For an existing PostgreSQL installation, follow the [staging instructions](deployment.md)
from the project directory, substituting `my_extension` for `char_count_zig`.

After installing the files, connect to the development database and check the
function exported by the template.

```sql
CREATE EXTENSION my_extension;
SELECT hello();
```

To rename the extension, update the build configuration, manifest, control
and SQL filenames, module path and README together. Keep the control file's
default version aligned with the install script. See [writing extensions](extensions.md)
to add another function and [testing](testing.md) to check its behavior.

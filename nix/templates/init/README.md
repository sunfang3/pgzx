My Extension
============

## Development

1. Start development shell

```
$ nix develop
```

2. Relocate the postgres installation into our development environment and create a database.

```
$ pglocal && pginit
```

3. Start the local postgres development server

```
$ pgstart
```

4. Fetch the pgzx source archive for the revision you want to use. This command records its URL and hash in `build.zig.zon`. Select a pgzx revision that supports Zig 0.17.1.

```
$ zig fetch --save=pgzx https://github.com/xataio/pgzx/archive/main.tar.gz
```

5. Compile and install the extension into the development server

```
$ zig build -freference-trace -p $PG_HOME
...

$ psql -U postgres -c 'CREATE EXTENSION my_extension'
```

6. Verify extension is working

```
$ psql -U postgres -c 'SELECT hello()'
```

7. Stop development server

```
$ pgstop
```

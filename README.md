<div align="center">
  <img src="brand-kit/banner/pgzx-banner-github@2x.png" alt="pgzx logo" />
</div>

<p align="center">
  <a href="https://github.com/xataio/pgzx/blob/main/LICENSE"><img src="https://img.shields.io/badge/License-Apache_2.0-green" alt="License - Apache 2.0"></a>&nbsp;
  <a href="https://github.com/xataio/pgzx/actions?query=branch%3Amain"><img src="https://github.com/xataio/pgzx/actions/workflows/check.yaml/badge.svg" alt="CI Build"></a> &nbsp;
  <a href="https://xata.io/discord"><img src="https://img.shields.io/discord/996791218879086662?label=Discord" alt="Discord"></a> &nbsp;
  <a href="https://twitter.com/xata"><img src="https://img.shields.io/twitter/follow/xata?style=flat" alt="X (formerly Twitter) Follow" /> </a>
</p>


# pgzx - Create Postgres Extensions with Zig!

`pgzx` is a library for developing PostgreSQL extensions written in Zig. It provides a set of utilities (e.g. error handling, memory allocators, wrappers) as well as a development environment that simplifies integrating with the Postgres code base.

## Why Zig?

[Zig](https://ziglang.org/) is a small and simple language that aims to be a "modern C" and make system-level code bases easier to maintain. It provides safe memory management, compilation time code execution (comptime), and a rich standard library.

Zig can interact with C code quite naturally: it supports the C ABI, can work with C pointers and types directly, it can import header files and even translate C code to Zig code. Thanks to this interoperability, a Postgres extension written in Zig can, theoretically, accomplish anything that a C extension can. This means you get full power AND a modern language and standard library to write your extension.

While in theory you can write any extension in Zig that you could in C, in practice you will need to make sense of a lot of Postgres internals in order to know how to correctly use them from Zig. Also, Postgres makes extensive use of macros, and not all of them can be translated automatically. This is where pgzx comes in: it provides a set of Zig modules that make the development of Postgres Extensions in Zig much simpler.

## Extensions

[pg_simple](extensions/pg_simple/) brings Chinese, pinyin and initials search
to PostgreSQL. It builds native `tsvector` and `tsquery` values for GIN indexes
and includes highlighting, byte offsets and snippets.

## Examples

The following sample extensions (ordered from simple to complex) show how to use pgzx:

| Extension                                  | Description |
|--------------------------------------------|-------------|
| [char_count_zig](examples/char_count_zig/) | Adds a function that counts how many times a particular character shows up in a string. Shows how to register a function and how to interpret the parameters. |
| [pghostname_zig](examples/pghostname_zig/) | Adds a function that returns the database server's host name. |
| [sqlfns](examples/sqlfns/) | Compares raw and typed function calls, optional results and ordered SQL assembly. |
| [spi_sql](examples/spi_sql/) | Uses PostgreSQL's Server Programming Interface to query and insert rows. |
| [sort_support](examples/sort_support/) | Registers a B-tree operator class and a native sort comparator through an internal argument. |
| [pg_audit_zig](examples/pgaudit_zig/)      | Inspired by the pgaudit C extension, this one registers callbacks to multiple hooks and uses more advanced error handling and memory allocation patterns. |

## Getting started

Use **Zig 0.17.1** and PostgreSQL **16, 17 or 18**. To compile an example
without Nix, install matching server headers and libpq development files.
Select your server's `pg_config` and run these commands from the repository root.

```sh
export PG_CONFIG=/usr/lib/postgresql/18/bin/pg_config
cd examples/char_count_zig
zig build -Dpg-install-root=/usr -p ./stage
```

This stages files locally. For a running test database, follow the
[development guide](guide/development.md).

## Docs

| Goal | Guide |
| --- | --- |
| Start a project | [Create an extension](guide/getting-started.md) |
| Register functions and manage memory and errors | [Writing extensions](guide/extensions.md) |
| Build install and upgrade scripts | [SQL assembly](examples/sqlfns/README.md) |
| Run unit and regression tests | [Testing](guide/testing.md) |
| Package, install and upgrade | [Deployment](guide/deployment.md) |
| Set up Nix or debug PostgreSQL | [Local development](guide/development.md) |

Browse the [published API reference](https://xataio.github.io/pgzx/) or run
`zig build serve_docs` from the repository root for this checkout's API.
Write guides in `guide/` because the docs build replaces `docs/`.

## Status/Roadmap

pgzx is currently under heavy development by the [Xata](https://xata.io) team. If you want to try Zig for writing PostgreSQL extensions, it is easier with pgzx than without, but expect breaking changes and potential instability. If you need help, join us on the [Xata discord](https://xata.io/discord).

* Utilities
  * [ ] Postgres versions (compile and test)
    * [ ] Postgres 14
    * [ ] Postgres 15
    * [x] Postgres 16
    * [x] Postgres 17
    * [x] Postgres 18
  * [x] Logging
  * [x] Error handling
  * [x] Memory context allocators
  * [x] Function manager
  * [x] Background worker process
  * [x] LWLocks
  * [x] Signals and interrupts
  * [x] String formatting
  * [ ] Shared memory
  * [ ] SPI
  * Postgres data structures wrappers:
    * Array based list (List)
        * [x] Pointer list
        * [ ] int list
        * [ ] oid list
        * ...
    * [ ] Single list
    * [ ] Double list
    * [x] Hash tables
* Development environment
  * [ ] Download and vendor Postgres source code
  * [x] Compile example extensions against the Postgres source code
  * [x] Build target to run Postgres regression tests
  * [x] Run unit tests in the Postgres environment
  * [ ] Provide a standard way to test extensions from separate repos
* Packaging
  * [x] Add support for Zig packaging



## Contributing

Start with [local development](guide/development.md) and [testing](guide/testing.md).

## See also

* [pgrx](https://github.com/pgcentralfoundation/pgrx) - Similar project but for Rust, it served as an inspiration for this project.
* [pg_tle](https://github.com/aws/pg_tle) - Trusted Language Extensions for PostgreSQL.

## License

This project is licensed under the Apache License 2.0 - see the [LICENSE](LICENSE) file for details.

## Support

If you have any questions, encounter issues, or need assistance, open an issue in this repository or join our [Discord](https://xata.io/discord), and our community will be happy to help.


<br>
<p align="right">Made with :heart: by <a href="https://xata.io">Xata 🦋</a></p>

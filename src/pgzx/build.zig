const std = @import("std");

const Step = std.Build.Step;
const LazyPath = std.Build.LazyPath;
const AddCSourceFilesOptions = std.Build.Module.AddCSourceFilesOptions;

const Build = @This();

std_build: *std.Build,
paths: Paths,
options: struct {
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
},
debug: DebugOptions,

modules: struct {
    builder: *Build = undefined,

    const Self = @This();

    fn loadModule(mods: Self, name: []const u8) *std.Build.Module {
        const dep = mods.builder.std_build.dependency("pgzx", mods.builder.options);
        return dep.module(name);
    }

    pub fn pgzx(mods: Self) *std.Build.Module {
        return mods.loadModule("pgzx");
    }

    pub fn pgsys(mods: Self) *std.Build.Module {
        return mods.loadModule("pgzx_pgsys");
    }
},

// We use project to collect common build optoins and resources.
//
// When creating the docs or build and install steps, `Compile` step is
// directly configured to emit these kind of resources. Because we do not
// always want to emit everything we are forced to create separate `Compile`
// step instances for the different commands we want to run. The `Project`
// struct helps us to create properly configured resources, including
// dependencies.
//
pub const Project = struct {
    pgbuild: *Build,
    build: *std.Build,
    deps: struct {
        pgzx: *std.Build.Module,
    },
    options: std.StringArrayHashMapUnmanaged(*Step.Options),
    config: Config,

    // C support
    includePaths: std.ArrayList(LazyPath),
    libraryPaths: std.ArrayList(LazyPath),
    cSourcesFiles: std.ArrayList(AddCSourceFilesOptions),

    pub const Config = struct {
        name: []const u8,
        version: ExtensionVersion,

        root_dir: []const u8,
        root_source_file: ?[]const u8 = null,

        extension_dir: ?[]const u8 = null,
    };

    pub fn init(b: *std.Build, c: Config) Project {
        const pgbuild = Build.create(b, .{
            .target = b.standardTargetOptions(.{}),
            .optimize = b.standardOptimizeOption(.{}),
            .debug = .{
                .pg_config = false,
                .extension_lib = false,
            },
        });

        var proj_config = c;
        if (c.root_source_file == null) {
            const file_name = std.fmt.allocPrint(b.allocator, "{s}.zig", .{c.name}) catch unreachable;
            const src: []u8 = std.fs.path.join(b.allocator, &[_][]const u8{ c.root_dir, file_name }) catch unreachable;
            proj_config.root_source_file = src;
        }
        if (c.extension_dir == null) {
            proj_config.extension_dir = "./extension/";
        }

        return Project{
            .build = b,
            .pgbuild = pgbuild,
            .deps = .{
                .pgzx = pgbuild.modules.pgzx(),
            },
            .config = proj_config,
            .options = .empty,
            .includePaths = .empty,
            .libraryPaths = .empty,
            .cSourcesFiles = .empty,
        };
    }

    pub fn extensionLib(proj: Project) *Step.Compile {
        const lib = proj.pgbuild.addExtensionLib(.{
            .name = proj.config.name,
            .version = proj.config.version,
            .root_dir = proj.config.root_dir,
            .root_source_file = proj.build.path(proj.config.root_source_file.?),
        });
        var mod = lib.root_module;
        mod.addImport("pgzx", proj.deps.pgzx);

        var it = proj.options.iterator();
        while (it.next()) |kv| {
            mod.addOptions(kv.key_ptr.*, kv.value_ptr.*);
        }

        for (proj.includePaths.items) |path| {
            mod.addIncludePath(path);
        }
        for (proj.libraryPaths.items) |path| {
            mod.addLibraryPath(path);
        }
        for (proj.cSourcesFiles.items) |options| {
            mod.addCSourceFiles(options);
        }

        return lib;
    }

    pub fn installExtensionLib(proj: Project) *Step.InstallFile {
        return proj.pgbuild.addInstallExtensionLibArtifact(proj.extensionLib(), proj.config.name);
    }

    pub fn installExtensionDir(proj: Project) *Step.InstallDir {
        return proj.pgbuild.addInstallExtensionDir(proj.config.extension_dir.?);
    }

    /// Install ordered SQL fragments as name--version.sql, or as an upgrade
    /// from the supplied version. Keep fragments outside extension_dir.
    pub fn installSql(proj: Project, options: struct {
        sources: []const LazyPath,
        from: ?ExtensionVersion = null,
        to: ?ExtensionVersion = null,
    }) *Step.InstallFile {
        if (options.sources.len == 0) @panic("installSql requires at least one source");
        const b = proj.build;
        const dep = b.dependency("pgzx", proj.pgbuild.options);
        const run = b.addRunFile(dep.namedLazyPath("assemble_sql"));
        const to = options.to orelse proj.config.version;
        const prefix = if (options.from) |v|
            b.fmt("{s}--{d}.{d}", .{ proj.config.name, v.major, v.minor })
        else
            proj.config.name;
        const filename = b.fmt("{s}--{d}.{d}.sql", .{ prefix, to.major, to.minor });
        const output = run.addOutputFileArg(filename);
        for (options.sources) |source| run.addFileArg(source);
        return b.addInstallFile(output, b.pathJoin(&.{ proj.pgbuild.getExtensionDir(), filename }));
    }

    pub fn addOptions(proj: *Project, module_name: []const u8, options: *Step.Options) void {
        proj.options.put(proj.build.allocator, module_name, options) catch unreachable;
    }

    pub fn addIncludePath(proj: *Project, path: LazyPath) void {
        proj.includePaths.append(proj.build.allocator, path) catch unreachable;
    }

    pub fn addLibraryPath(proj: *Project, path: LazyPath) void {
        proj.libraryPaths.append(proj.build.allocator, path) catch unreachable;
    }

    pub fn addCSourceFiles(proj: *Project, options: AddCSourceFilesOptions) void {
        proj.cSourcesFiles.append(proj.build.allocator, options) catch unreachable;
    }
};

pub const DebugOptions = struct {
    pg_config: bool = false,
    extension_dir: bool = false,
    extension_lib: bool = false,
};

const Paths = struct {
    cwd: ?[]const u8 = null,
    bin_dir: ?[]const u8 = null,
    lib_dir: ?[]const u8 = null,
    pg_home: ?[]const u8 = null,
    include_dir: ?[]const u8 = null,
    include_server_dir: ?[]const u8 = null,
    package_lib_dir: ?[]const u8 = null,
    shared_dir: ?[]const u8 = null,
    extension_dir: ?[]const u8 = null,
    pg_regress_path: ?[]const u8 = null,
    psql_path: ?[]const u8 = null,
};

pub const ExtensionVersion = struct {
    major: u32,
    minor: u32,
};

pub const InstallExtension = struct {
    lib: *Step.Compile,
    extension_dir: *Step.InstallDir,
    step: *Step,

    pub const Options = struct {
        // plugin opts
        name: []const u8,
        version: ExtensionVersion,

        // paths
        root_dir: ?[]const u8 = null,
        root_source_file: ?LazyPath = null,
        extension_dir: ?[]const u8 = null,

        // shared library options
        target: ?std.Build.ResolvedTarget = null,
        optimize: ?std.builtin.OptimizeMode = null,
        single_threaded: bool = true,
        link_libc: bool = true,
        link_allow_shlib_undefined: bool = true,
    };

    pub fn create(b: *Build, options: Options) *InstallExtension {
        const root_dir = options.root_dir orelse
            b.std_build.pathJoin(&[_][]const u8{ "src/", options.name });

        const lib = b.addExtensionLib(.{
            .name = options.name,
            .version = options.version,
            .root_dir = root_dir,
            .root_source_file = options.root_source_file,
            .link_libc = options.link_libc,
        });

        const extension_dir = b.addInstallExtensionDir(
            resolvePath(b, root_dir, options.extension_dir, "extension") orelse @panic("root_dir or extension_dir"),
        );

        const install_ext = b.std_build.allocator.create(InstallExtension) catch @panic("OOM");
        install_ext.* = .{
            .lib = lib,
            .step = b.joinSteps("install_extension", .{
                &b.addInstallExtensionLibArtifact(lib, options.name).step,
                &extension_dir.step,
            }),
            .extension_dir = extension_dir,
        };
        return install_ext;
    }
};

pub const RunExec = Step.Run;

fn runCommand(b: *Build, name: []const u8, argv: []const []const u8) *RunExec {
    const run = b.std_build.addSystemCommand(argv);
    run.setName(name);
    run.setCwd(b.std_build.path("."));
    run.stdio = .inherit;
    return run;
}

pub const InitOptions = struct {
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    debug: DebugOptions = .{},
};

pub fn create(std_build: *std.Build, options: InitOptions) *Build {
    // PostgreSQL's installation can change independently of the build files.
    std_build.graph.poisonCache();
    const b = std_build.allocator.create(Build) catch @panic("OOM");
    b.* = .{
        .std_build = std_build,
        .paths = .{ .pg_home = std_build.option(
            []const u8,
            "pg-install-root",
            "Base directory containing PostgreSQL's library and share directories",
        ) orelse std_build.graph.environ_map.get("PG_HOME") },
        .options = .{
            .target = options.target,
            .optimize = options.optimize,
        },
        .debug = options.debug,
        .modules = .{},
    };
    b.*.modules.builder = b;
    return b;
}

pub fn getIncludeDir(b: *Build) []const u8 {
    return b.getPath(&b.paths.include_dir, "--includedir");
}

pub fn getIncludeServerDir(b: *Build) []const u8 {
    return b.getPath(&b.paths.include_server_dir, "--includedir-server");
}

pub fn getPackageLibDir(b: *Build) []const u8 {
    return b.getPath(&b.paths.package_lib_dir, "--pkglibdir");
}

pub fn getLibDir(b: *Build) []const u8 {
    return b.getPath(&b.paths.lib_dir, "--libdir");
}
pub fn getSharedDir(b: *Build) []const u8 {
    return b.relativeToPostgres(b.getPath(&b.paths.shared_dir, "--sharedir"));
}

pub fn getBinDir(b: *Build) []const u8 {
    return b.getPath(&b.paths.bin_dir, "--bindir");
}

pub fn getExtensionDir(b: *Build) []const u8 {
    b.paths.extension_dir = b.paths.extension_dir orelse blk: {
        const shared = installPath(b.getSharedDir()) orelse "share/postgresql";
        break :blk b.std_build.pathJoin(&[_][]const u8{ shared, "extension" });
    };
    return b.paths.extension_dir.?;
}

pub fn getPGRegressPath(b: *Build) []const u8 {
    b.paths.pg_regress_path = b.paths.pg_regress_path orelse blk: {
        const pgxs = b.runPGConfig("--pgxs");
        const makefiles = std.fs.path.dirname(pgxs).?;
        const src = std.fs.path.dirname(makefiles).?;
        break :blk b.std_build.pathJoin(&.{ src, "test", "regress", "pg_regress" });
    };
    return b.paths.pg_regress_path.?;
}

pub fn getPsqlPath(b: *Build) []const u8 {
    b.paths.psql_path = b.paths.psql_path orelse blk: {
        const bin_dir = b.getBinDir();
        break :blk b.std_build.pathJoin(&[_][]const u8{ bin_dir, "psql" });
    };
    return b.paths.psql_path.?;
}

const ExtensionLibOptions = struct {
    name: []const u8,
    version: ExtensionVersion,
    root_dir: ?[]const u8 = null,
    root_source_file: ?LazyPath = null,
    link_libc: bool = true,
};

pub fn addExtensionLib(b: *Build, options: ExtensionLibOptions) *Step.Compile {
    const root_dir = options.root_dir orelse
        b.std_build.pathJoin(&[_][]const u8{ "src/", options.name });

    const module = b.std_build.createModule(.{
        .root_source_file = b.resolveLazyPath(root_dir, options.root_source_file, "main.zig"),
        .target = b.options.target,
        .optimize = b.options.optimize,
        .link_libc = options.link_libc,
    });
    const lib = b.std_build.addLibrary(.{
        .name = options.name,
        .linkage = .dynamic,
        .version = .{
            .major = options.version.major,
            .minor = options.version.minor,
            .patch = 0,
        },
        .root_module = module,
    });
    module.addIncludePath(.{
        .cwd_relative = b.getIncludeServerDir(),
    });
    lib.linker_allow_shlib_undefined = true;
    return lib;
}

pub fn installSharedLibExtension(b: *Build, artifact: *Step.Compile, ext_path: []const u8) void {
    b.std_build.getInstallStep().dependOn(&b.std_build.addInstallArtifact(artifact, .{
        .dest_dir = .{
            .override = .{
                .custom = b.std_build.pathJoin(&[_][]const u8{
                    b.getLibDir(),
                    ext_path,
                }),
            },
        },
    }).step);
}

pub fn addInstallExtension(b: *Build, options: InstallExtension.Options) *InstallExtension {
    return InstallExtension.create(b, options);
}

pub fn installExtension(b: *Build, options: InstallExtension.Options) *InstallExtension {
    const ext = b.addInstallExtension(options);
    b.std_build.getInstallStep().dependOn(ext.step);
    return ext;
}

pub fn installExtensionLibArtifact(b: *Build, artifact: *Step.Compile, name: []const u8) *Step.InstallFile {
    const file_artifact = b.addInstallExtensionLibArtifact(artifact, name);
    b.std_build.getInstallStep().dependOn(&file_artifact.step);
    return file_artifact;
}

pub fn addInstallExtensionLibArtifact(b: *Build, artifact: *Step.Compile, name: []const u8) *Step.InstallFile {
    const lib_suffix = artifact.rootModuleTarget().dynamicLibSuffix();
    const plugin_name = std.fmt.allocPrint(b.std_build.allocator, "{s}{s}", .{ name, lib_suffix }) catch @panic("OOM");

    const package_lib_dir = b.getPackageLibDir();
    const target_lib_dir = installPath(b.relativeToPostgres(package_lib_dir)) orelse "lib";

    const artifact_file = artifact.getEmittedBin();
    if (b.debug.extension_lib) {
        std.debug.print("pg_home: {s}\n", .{b.getPGHome()});
        std.debug.print("Package lib dir: {s}\n", .{package_lib_dir});

        std.debug.print("Configure step: install extension lib: {s} -> {s}/{s}\n", .{
            artifact_file.getDisplayName(),
            target_lib_dir,
            plugin_name,
        });
    }

    return b.std_build.addInstallFileWithDir(
        artifact_file,
        .{ .custom = target_lib_dir },
        plugin_name,
    );
}

pub fn addInstallExtensionDir(b: *Build, source_dir: []const u8) *Step.InstallDir {
    const source_dir_path = b.std_build.path(source_dir);
    const ext_dir = b.getExtensionDir();

    if (b.debug.extension_dir) {
        std.debug.print("Configure step: install extension dir: {s} -> {s}\n", .{ source_dir, ext_dir });
    }

    return b.std_build.addInstallDirectory(.{
        .source_dir = source_dir_path,
        .install_dir = .prefix,
        .install_subdir = ext_dir,
    });
}

pub fn installExtensionDir(b: *Build, source_dir: []const u8) void {
    b.std_build.getInstallStep().dependOn(&b.addInstallExtensionDir(source_dir).step);
}

pub const PGRegressOptions = struct {
    scripts: []const []const u8,
    root_dir: []const u8,

    db_user: ?[]const u8 = null,
    db_host: ?[]const u8 = null,
    db_port: ?u16 = null,
    db_name: ?[]const u8 = null,
    debug: bool = false,
    create_role: ?[]const u8 = null,
    load_extensions: ?[]const []const u8 = null,
};

pub fn addRegress(b: *Build, options: PGRegressOptions) *RunExec {
    const pg_regress_tool = b.getPGRegressPath();
    const root_dir = options.root_dir;
    const runner = runCommand(b, "pg_regress", &[_][]const u8{
        pg_regress_tool,
        "--bindir",
        b.getBinDir(),
        "--inputdir",
        root_dir,
        "--outputdir",
        root_dir,
        "--expecteddir",
        root_dir,
    });

    if (options.db_host) |db_host| {
        runner.addArgs(&[_][]const u8{ "--host", db_host });
    }
    if (options.db_port) |db_port| {
        runner.addArgs(&[_][]const u8{
            "--port",
            std.fmt.allocPrint(b.std_build.allocator, "{d}", .{db_port}) catch @panic("OOM"),
        });
    }
    if (options.db_user) |db_user| {
        runner.addArgs(&[_][]const u8{ "--user", db_user });
    }
    if (options.db_name) |db_name| {
        runner.addArgs(&[_][]const u8{ "--dbname", db_name });
    }
    if (options.create_role) |create_role| {
        runner.addArgs(&[_][]const u8{ "--create-role", create_role });
    }
    if (options.debug) {
        runner.addArgs(&[_][]const u8{"--debug"});
    }
    if (options.load_extensions) |list| {
        for (list) |ext| {
            runner.addArgs(&[_][]const u8{ "--load-extension", ext });
        }
    }

    runner.addArgs(options.scripts);
    return runner;
}

pub const RunTestsOptions = struct {
    name: []const u8,

    db_user: ?[]const u8 = null,
    db_host: ?[]const u8 = null,
    db_port: ?u16 = null,
    db_name: ?[]const u8 = null,
};

/// This runs the following SQL commands:
///
///  DROP FUNCTION IF EXISTS run_tests;
///  CREATE FUNCTION run_tests() RETURNS INTEGER AS '\''$libdir/{name}'\'' LANGUAGE C IMMUTABLE;
///  SELECT run_tests();
pub fn addRunTests(b: *Build, options: RunTestsOptions) *RunExec {
    const sql = std.fmt.allocPrint(
        b.std_build.allocator,
        \\ SET LOCAL check_function_bodies = off;
        \\ DROP FUNCTION IF EXISTS run_tests;
        \\ CREATE FUNCTION run_tests() RETURNS INTEGER AS '$libdir/{s}' LANGUAGE C IMMUTABLE;
        \\ SELECT run_tests();
    ,
        .{options.name},
    ) catch @panic("OOM");
    const psql_exe = b.getPsqlPath();
    const runner = runCommand(b, "run_tests_psql", &[_][]const u8{
        psql_exe,
        "-X",
        "-v",
        "ON_ERROR_STOP=1",
        "-c",
        sql,
    });

    if (options.db_host) |db_host| {
        runner.addArgs(&[_][]const u8{ "--host", db_host });
    }
    if (options.db_port) |db_port| {
        runner.addArgs(&[_][]const u8{
            "--port",
            std.fmt.allocPrint(b.std_build.allocator, "{d}", .{db_port}) catch @panic("OOM"),
        });
    }
    if (options.db_user) |db_user| {
        runner.addArgs(&[_][]const u8{ "--user", db_user });
    }
    if (options.db_name) |db_name| {
        runner.addArgs(&[_][]const u8{ "--dbname", db_name });
    }
    return runner;
}

fn getPath(b: *Build, path: *?[]const u8, question: []const u8) []const u8 {
    if (path.* == null) path.* = b.runPGConfig(question);
    return path.*.?;
}

fn relativeToPostgres(b: *Build, path: []const u8) []const u8 {
    const home = b.getPGHome();
    const builder = b.std_build;
    return std.fs.path.relativeAlloc(
        builder.allocator,
        home,
        &builder.graph.environ_map,
        home,
        path,
    ) catch @panic("failed to make PostgreSQL installation path relative");
}

fn installPath(relative: []const u8) ?[]const u8 {
    if (std.mem.eql(u8, relative, "..") or std.mem.startsWith(u8, relative, ".." ++ std.fs.path.sep_str) or std.fs.path.isAbsolute(relative)) {
        return null;
    }
    return relative;
}

pub fn runPGConfig(b: *Build, question: []const u8) []const u8 {
    const builder = b.std_build;
    const pg_config = builder.graph.environ_map.get("PG_CONFIG") orelse "pg_config";
    if (b.debug.pg_config) {
        std.debug.print("Running {s} {s}\n", .{ pg_config, question });
    }

    const output = builder.run(&.{ pg_config, question });
    const path = std.mem.trim(u8, output, &std.ascii.whitespace);
    if (path.len == 0) @panic("pg_config returned an empty path");

    if (b.debug.pg_config) {
        std.debug.print("pg_config returned: {s}\n", .{path});
    }
    return path;
}

pub fn getPGHome(b: *Build) []const u8 {
    b.paths.pg_home = b.paths.pg_home orelse blk: {
        const bindir = b.getBinDir();
        break :blk std.fs.path.dirname(bindir);
    };
    return b.paths.pg_home.?;
}

fn resolveLazyPath(b: *Build, root_dir: []const u8, p: ?LazyPath, comptime default: []const u8) ?LazyPath {
    if (p) |configured_path| {
        return configured_path;
    }
    if (resolvePath(b, root_dir, null, default)) |path| {
        return .{
            .cwd_relative = path,
        };
    }
    return null;
}

fn resolvePath(b: *Build, root_dir: []const u8, p: ?[]const u8, default: []const u8) ?[]const u8 {
    if (p) |configured_path| {
        return configured_path;
    }
    return b.std_build.pathJoin(&[_][]const u8{ root_dir, default });
}

fn joinSteps(b: *Build, name: []const u8, steps: anytype) *Step {
    const group = b.std_build.allocator.create(Step.TopLevel) catch @panic("OOM");
    group.* = .{
        .step = Step.init(.{ .tag = .top_level, .name = name, .owner = b.std_build }),
        .description = "",
    };
    inline for (steps) |step| group.step.dependOn(step);
    return &group.step;
}

const std = @import("std");
const PGBuild = @import("pgzx").Build;

pub fn build(b: *std.Build) void {
    const proj = PGBuild.Project.init(b, .{
        .name = "sort_support",
        .version = .{ .major = 0, .minor = 1 },
        .root_dir = "src",
        .root_source_file = "src/main.zig",
    });
    const install = b.getInstallStep();
    install.dependOn(&proj.installExtensionLib().step);
    install.dependOn(&proj.installExtensionDir().step);

    const tests = proj.pgbuild.addRegress(.{
        .db_user = "postgres",
        .root_dir = ".",
        .scripts = &.{"sort_support"},
    });
    tests.step.dependOn(install);
    b.step("pg_regress", "Test B-tree sort support").dependOn(&tests.step);
}

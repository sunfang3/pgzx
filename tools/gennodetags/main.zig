const std = @import("std");

const pg = @import("gennodetags_nodes");

const tagsOnly = std.StaticStringMap(void).initComptime([_]struct { []const u8 }{
    // Internal markers
    .{"T_Invalid"},

    // Tags for internal types
    .{"T_AllocSetContext"},
    .{"T_GenerationContext"},
    .{"T_SlabContext"},
    .{"T_WindowObjectData"},
    .{"T_BumpContext"},

    // List types (only tags, all use the `List` type)
    .{"T_IntList"},
    .{"T_OidList"},
    .{"T_XidList"},
});

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;
    const args = try init.minimal.args.toSlice(arena);
    if (args.len != 2)
        fatal("wrong number of arguments", .{});

    const file = std.Io.Dir.cwd().createFile(io, args[1], .{}) catch |err| {
        fatal("create file {s}: {t}\n", .{ args[1], err });
    };
    defer file.close(io);
    var buffer: [4096]u8 = undefined;
    var writer = file.writer(io, &buffer);
    const out = &writer.interface;

    try out.writeAll(
        \\pub const std = @import("std");
        \\
        \\pub const pg = @import("pgzx_pgsys");
        \\
        \\
    );

    // 1. collect all node tags into `node_tags` list using comptime reflection.
    @setEvalBranchQuota(50000);
    var node_tags: std.ArrayList([]const u8) = .empty;
    for (std.meta.declarations(pg)) |name| {
        if (std.mem.startsWith(u8, name, "T_")) {
            node_tags.append(arena, name) catch |err| {
                fatal("build node tags list: {}\n", .{err});
            };
        }
    }

    // 2. Create `Tag enum` with all known node tags.
    try out.writeAll("pub const Tag = enum (pg.NodeTag) {\n");
    for (node_tags.items) |tag| {
        const name = tag[2..];
        try out.print("{s} = pg.{s},\n", .{ name, tag });
    }
    try out.writeAll("};\n\n");

    // 3. Create types -> tags mappings. Only add tags for valid types.
    try out.writeAll("pub const TypeTagTable = .{\n");
    for (node_tags.items) |tag| {
        if (tagsOnly.has(tag))
            continue;

        const typeName = tag[2..];
        try out.writeAll(".{");
        try out.print("pg.{s}, pg.{s}", .{ tag, typeName });
        try out.writeAll("},\n");
    }
    try out.writeAll("};\n");

    try out.writeAll(
        \\pub inline fn findTag(comptime T: type) ?Tag {
        \\    inline for (TypeTagTable) |entry| {
        \\        if (entry[1] == T) {
        \\            return @enumFromInt(entry[0]);
        \\        }
        \\    }
        \\    return null;
        \\}
        \\
        \\pub inline fn findType(comptime tag: Tag) ?type {
        \\    const tag_int: c_int = @intCast(@intFromEnum(tag));
        \\    inline for (TypeTagTable) |entry| {
        \\        if (entry[0] == tag_int) {
        \\            return entry[1];
        \\        }
        \\    }
        \\    return null;
        \\}
    );

    try out.flush();
}

fn fatal(comptime format: []const u8, args: anytype) noreturn {
    std.debug.print(format, args);
    std.process.exit(1);
}

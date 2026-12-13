const std = @import("std");

/// Preserve SQL verbatim. Separate complete statements even when a fragment
/// ends with a line comment and has no final newline.
pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len < 3) return error.MissingSqlSource;
    const cwd = std.Io.Dir.cwd();
    const output = try cwd.createFile(io, args[1], .{});
    defer output.close(io);
    var out_buf: [8192]u8 = undefined;
    var writer = output.writer(io, &out_buf);
    for (args[2..], 1..) |path, i| {
        const input = try cwd.openFile(io, path, .{});
        defer input.close(io);
        var buf: [8192]u8 = undefined;
        var reader = input.reader(io, &buf);
        try writer.interface.print("-- fragment {d}\n", .{i});
        _ = try reader.interface.streamRemaining(&writer.interface);
        try writer.interface.writeByte('\n');
    }
    try writer.interface.flush();
}

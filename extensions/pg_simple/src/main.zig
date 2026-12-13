const std = @import("std");
const pgzx = @import("pgzx");
const pg = pgzx.pg;
const search = @import("search.zig");
const alloc = pgzx.mem.PGCurrentContextAllocator;
const Bytes = []const u8;

pub const panic = pgzx.PostgresPanic;

comptime {
    pgzx.PG_MODULE_MAGIC();
    pgzx.PG_FUNCTION_V1("simple_vector", vector);
    pgzx.PG_FUNCTION_V1("simple_query", query);
    pgzx.PG_FUNCTION_V1("simple_highlight", highlight);
    pgzx.PG_FUNCTION_V1("simple_highlight_pos", positions);
    pgzx.PG_FUNCTION_V1("simple_snippet", snippet);
}

fn parse(comptime parser: pg.PGFunction, out: *search.Buffer) !pg.Datum {
    try out.append(alloc, 0);
    return pgzx.err.wrap(pg.DirectFunctionCall1Coll, .{ parser, pg.InvalidOid, @as(pg.Datum, @intFromPtr(out.items.ptr)) });
}

fn vector(input: Bytes, pinyin: bool) !pg.Datum {
    var out: search.Buffer = .empty;
    try search.vector(&out, try search.tokenize(input, pinyin, 16383));
    return parse(&pg.tsvectorin, &out);
}

fn query(input: Bytes, pinyin: bool) !pg.Datum {
    var out: search.Buffer = .empty;
    try search.query(&out, try search.plan(input, pinyin));
    return parse(&pg.tsqueryin, &out);
}

const Matches = struct {
    doc: []const search.Token,
    marked: []const bool,

    fn init(input: Bytes, keywords: Bytes, pinyin: bool) !Matches {
        const doc = try search.tokenize(input, pinyin, 16383);
        return .{ .doc = doc, .marked = try search.hits(doc, try search.plan(keywords, pinyin)) };
    }

    // Choose the earliest highest-coverage window in linear time.
    fn bestStart(self: Matches, width: usize) usize {
        var score: usize = 0;
        var best: usize = 0;
        var start: usize = 0;
        for (self.marked, 0..) |hit, i| {
            if (hit) score += 1;
            if (i >= width and self.marked[i - width]) score -= 1;
            if (score > best) {
                best = score;
                start = (i + 1) -| width;
            }
        }
        return start;
    }

    // Merge only byte-adjacent hits, preserving original case and whitespace.
    fn runEnd(self: Matches, start: usize, limit: usize) usize {
        var i = start + 1;
        while (i < limit and self.marked[i] and self.doc[i - 1].end() == self.doc[i].start) i += 1;
        return i;
    }

    fn render(self: Matches, input: Bytes, width: usize, left: Bytes, right: Bytes) !Bytes {
        if (self.doc.len == 0) return input;
        const start = self.bestStart(width);
        const limit = @min(self.doc.len, start + width);
        var cursor = if (start == 0) 0 else self.doc[start].start;
        const end = if (limit == self.doc.len) input.len else self.doc[limit - 1].end();
        var out: search.Buffer = .empty;
        if (start > 0) try out.appendSlice(alloc, "…");
        var i = start;
        while (i < limit) {
            if (!self.marked[i]) {
                i += 1;
                continue;
            }
            const first = self.doc[i].start;
            try out.appendSlice(alloc, input[cursor..first]);
            i = self.runEnd(i, limit);
            cursor = self.doc[i - 1].end();
            if (left.len + right.len > 16 * 1024 * 1024 -| out.items.len) return pgzx.elog.Error(@src(), "Highlight markup too large", .{});
            try out.appendSlice(alloc, left);
            try out.appendSlice(alloc, input[first..cursor]);
            try out.appendSlice(alloc, right);
        }
        try out.appendSlice(alloc, input[cursor..end]);
        if (limit < self.doc.len) try out.appendSlice(alloc, "…");
        return out.items;
    }
};

fn highlight(input: Bytes, keywords: Bytes, left: Bytes, right: Bytes, pinyin: bool) !Bytes {
    const hits = try Matches.init(input, keywords, pinyin);
    return hits.render(input, hits.doc.len, left, right);
}

fn snippet(input: Bytes, keywords: Bytes, width: i32, left: Bytes, right: Bytes, pinyin: bool) !Bytes {
    if (width < 1) return pgzx.elog.Error(@src(), "max_tokens must be positive", .{});
    const hits = try Matches.init(input, keywords, pinyin);
    return hits.render(input, @intCast(width), left, right);
}

fn positions(input: Bytes, keywords: Bytes, pinyin: bool) !pg.Datum {
    const hits = try Matches.init(input, keywords, pinyin);
    var out: search.Buffer = .empty;
    try out.append(alloc, '[');
    var i: usize = 0;
    while (i < hits.doc.len) {
        if (!hits.marked[i]) {
            i += 1;
            continue;
        }
        if (out.items.len > 1) try out.append(alloc, ',');
        const start = hits.doc[i].start;
        i = hits.runEnd(i, hits.doc.len);
        try out.print(alloc, "[{d},{d}]", .{ start, hits.doc[i - 1].end() });
    }
    try out.append(alloc, ']');
    return parse(&pg.jsonb_in, &out);
}

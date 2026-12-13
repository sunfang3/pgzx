const std = @import("std");
const pgzx = @import("pgzx");
const alloc = pgzx.mem.PGCurrentContextAllocator;
const Bytes = []const u8;
pub const Buffer = std.ArrayList(u8);

const dictionary = @embedFile("readings.bin");

fn number(offset: usize) usize {
    return std.mem.readInt(u32, dictionary[offset..][0..4], .little);
}

// The embedded dictionary is immutable across all sessions and parallel workers.
fn readings(code: u21) Bytes {
    if (code < 0x3007) return "";
    const count = number(0);
    var lo: usize = 0;
    var hi = count;
    while (lo < hi) {
        const mid = (lo + hi) / 2;
        const key = number(4 + 8 * mid);
        if (key == code) {
            const start = 4 + 8 * count + number(8 + 8 * mid);
            return std.mem.sliceTo(dictionary[start..], 0);
        }
        if (key < code) lo = mid + 1 else hi = mid;
    }
    return "";
}

const Kind = enum { letters, digits, other };
pub const Token = struct {
    text: Bytes,
    aliases: Bytes,
    start: usize,
    kind: Kind,

    pub fn end(self: Token) usize {
        return self.start + self.text.len;
    }

    fn matches(self: Token, term: Bytes, prefix: bool) bool {
        if (match(self.text, term, prefix)) return true;
        var it = std.mem.tokenizeScalar(u8, self.aliases, ' ');
        while (it.next()) |alias| {
            if (match(alias, term, prefix)) return true;
        }
        return false;
    }

    fn match(word: Bytes, term: Bytes, prefix: bool) bool {
        return if (prefix) std.mem.startsWith(u8, word, term) else std.mem.eql(u8, word, term);
    }
};

pub fn tokenize(input: Bytes, pinyin: bool, limit: usize) ![]Token {
    if (pgzx.pg.GetDatabaseEncoding() != pgzx.pg.PG_UTF8) return pgzx.elog.Error(@src(), "pg_simple requires a UTF8 database", .{});
    var tokens: std.ArrayList(Token) = .empty;
    var i: usize = 0;
    while (i < input.len) {
        const first = input[i];
        const start = i;
        i += 1;
        if (first <= ' ' or first == 127) continue;
        if (tokens.items.len == limit) return pgzx.elog.Error(@src(), "Token count exceeds {d}", .{limit});
        var kind: Kind = .other;
        var aliases: Bytes = "";
        if (std.ascii.isAlphabetic(first)) {
            kind = .letters;
            while (i < input.len and std.ascii.isAlphabetic(input[i])) i += 1;
        } else if (std.ascii.isDigit(first)) {
            kind = .digits;
            while (i < input.len and std.ascii.isDigit(input[i])) i += 1;
        } else if (first >= 128) {
            i = start + try std.unicode.utf8ByteSequenceLength(first);
            if (pinyin) aliases = readings(try std.unicode.utf8Decode(input[start..i]));
        }
        if (i - start >= 2047) return pgzx.elog.Error(@src(), "Token exceeds 2046 bytes", .{});
        const raw = input[start..i];
        const text = if (kind == .letters) std.ascii.lowerString(try alloc.alloc(u8, raw.len), raw) else raw;
        try tokens.append(alloc, .{ .text = text, .start = start, .kind = kind, .aliases = aliases });
    }
    return tokens.items;
}

// Both PostgreSQL input parsers accept single quoted lexemes with doubled
// quotes and backslashes. No user input is treated as a query operator.
fn quote(out: *Buffer, word: Bytes) !void {
    try out.append(alloc, '\'');
    for (word) |c| {
        if (c == '\'' or c == '\\') try out.append(alloc, c);
        try out.append(alloc, c);
    }
    try out.append(alloc, '\'');
}

pub fn vector(out: *Buffer, tokens: []const Token) !void {
    for (tokens, 1..) |token, pos| {
        try quote(out, token.text);
        try out.print(alloc, ":{d} ", .{pos});
        var it = std.mem.tokenizeScalar(u8, token.aliases, ' ');
        while (it.next()) |alias| {
            try out.print(alloc, "{s}:{d} ", .{ alias, pos });
        }
    }
}

fn syllables(comptime file: Bytes) [std.mem.countScalar(u8, file, '\n')]Bytes {
    @setEvalBranchQuota(50000);
    var result: [std.mem.countScalar(u8, file, '\n')]Bytes = undefined;
    var lines = std.mem.tokenizeScalar(u8, file, '\n');
    for (&result) |*word| word.* = lines.next().?;
    return result;
}

const valid = syllables(@embedFile("valid.txt"));
const partial = syllables(@embedFile("prefix.txt"));

fn contains(table: []const Bytes, syllable: Bytes) bool {
    var lo: usize = 0;
    var hi = table.len;
    while (lo < hi) {
        const mid = (lo + hi) / 2;
        switch (std.mem.order(u8, table[mid], syllable)) {
            .eq => return true,
            .lt => lo = mid + 1,
            .gt => hi = mid,
        }
    }
    return false;
}

// A set bit after letter i ends a syllable. Each query word can match the
// literal, a sequence of initials, or any legal split with a final prefix.
const Splitter = struct {
    paths: std.ArrayList(u32) = .empty,
    suffixes: [21]u32 = @splat(0),

    fn visit(self: *Splitter, start: usize, mask: u32) !void {
        var choices = self.suffixes[start];
        while (choices != 0) {
            const next = @ctz(choices);
            choices &= choices - 1;
            if (next == 0) {
                if (mask != 0 and mask != self.paths.items[1]) {
                    if (self.paths.items.len >= 128) return pgzx.elog.Error(@src(), "Too many pinyin alternatives, separate syllables with spaces", .{});
                    try self.paths.append(alloc, mask);
                }
            } else {
                try self.visit(next, mask | (@as(u32, 1) << @intCast(next - 1)));
            }
        }
    }

    fn split(self: *Splitter, word: Bytes) !void {
        try self.paths.append(alloc, 0);
        if (word.len < 2 or word.len > 20) return;
        try self.paths.append(alloc, (@as(u32, 1) << @intCast(word.len - 1)) - 1);
        // Work backwards so invalid tails are never explored recursively.
        var i = word.len;
        while (i > 0) {
            i -= 1;
            for (i + 1..@min(i + 6, word.len) + 1) |j| {
                const part = word[i..j];
                if (j == word.len) {
                    if (part.len == 1 or contains(&valid, part) or contains(&partial, part)) self.suffixes[i] |= 1;
                } else if (self.suffixes[j] != 0 and contains(&valid, part)) {
                    self.suffixes[i] |= @as(u32, 1) << @intCast(j);
                }
            }
        }
        try self.visit(0, 0);
    }
};

const Phrase = struct {
    parts: []const Bytes,
    prefix: bool,

    fn matches(self: Phrase, doc: []const Token) bool {
        if (doc.len < self.parts.len) return false;
        for (self.parts, 0..) |part, i| {
            if (!doc[i].matches(part, self.prefix and i + 1 == self.parts.len)) return false;
        }
        return true;
    }
};

const Group = []const Phrase;

pub fn plan(input: Bytes, pinyin: bool) ![]const Group {
    const tokens = try tokenize(input, false, 128);
    const groups = try alloc.alloc(Group, tokens.len);
    var terms: usize = 0;
    for (tokens, groups) |token, *group| {
        var splitter: Splitter = .{};
        if (pinyin and token.kind == .letters) {
            try splitter.split(token.text);
        } else try splitter.paths.append(alloc, 0);
        const phrases = try alloc.alloc(Phrase, splitter.paths.items.len);
        for (phrases, splitter.paths.items) |*phrase, mask| {
            const size = 1 + @as(usize, @popCount(mask));
            terms += size;
            if (terms > 1024) return pgzx.elog.Error(@src(), "Query exceeds 1024 expanded terms", .{});
            const parts = try alloc.alloc(Bytes, size);
            var start: usize = 0;
            var cuts = mask;
            for (parts) |*part| {
                const end = if (cuts == 0) token.text.len else @as(usize, @ctz(cuts)) + 1;
                part.* = token.text[start..end];
                start = end;
                cuts &= cuts -| 1;
            }
            phrase.* = .{ .parts = parts, .prefix = token.kind != .other };
        }
        group.* = phrases;
    }
    return groups;
}

pub fn query(out: *Buffer, groups: []const Group) !void {
    for (groups, 0..) |group, i| {
        if (i != 0) try out.appendSlice(alloc, " & ");
        try out.append(alloc, '(');
        for (group, 0..) |phrase, j| {
            if (j != 0) try out.appendSlice(alloc, " | ");
            for (phrase.parts, 0..) |part, k| {
                if (k != 0) try out.appendSlice(alloc, " <-> ");
                try quote(out, part);
            }
            if (phrase.prefix) try out.appendSlice(alloc, ":*");
        }
        try out.append(alloc, ')');
    }
}

pub fn hits(doc: []const Token, groups: []const Group) ![]bool {
    const marks = try alloc.alloc(bool, doc.len);
    @memset(marks, false);
    for (groups) |group| {
        var found = false;
        for (group) |phrase| {
            for (0..doc.len) |i| {
                if (phrase.matches(doc[i..])) {
                    found = true;
                    @memset(marks[i..][0..phrase.parts.len], true);
                }
            }
        }
        if (!found) {
            @memset(marks, false);
            break;
        }
    }
    return marks;
}

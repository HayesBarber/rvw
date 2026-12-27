const std = @import("std");
const model = @import("../../app/model.zig");
const patch = @import("../diff/git/patch.zig");
const literal = @import("literal.zig");
const TextSearchProvider = @import("interface.zig").TextSearchProvider(.file);

pub const LiteralFileSearchProvider = struct {
    allocator: std.mem.Allocator,

    pub fn interface(self: *LiteralFileSearchProvider) TextSearchProvider {
        return .{ .context = self, .vtable = &.{ .search = search } };
    }

    fn search(context: *anyopaque, _: std.Io, content: model.FileContent, query: []const u8) !model.FileSearchResult {
        const self: *const LiteralFileSearchProvider = @ptrCast(@alignCast(context));
        var arena = std.heap.ArenaAllocator.init(self.allocator);
        errdefer arena.deinit();
        var results: Results = .{ .allocator = arena.allocator(), .query = query };
        switch (content) {
            .file => |file| try results.appendFile(file.file.contents, .new),
            .diff => |diff| {
                if (diff.patchHunks) |hunks| {
                    try results.appendDiff(diff.oldFile.?.contents, diff.newFile.?.contents, hunks);
                } else if (diff.newFile) |file| {
                    try results.appendFile(file.contents, .new);
                } else if (diff.oldFile) |file| {
                    try results.appendFile(file.contents, .old);
                }
            },
            .unavailable => unreachable,
        }
        return .{ .matches = results.matches.items, .count = results.count, .arena = arena };
    }
};

const Source = struct {
    remaining: []const u8,
    side: model.TextSearchSide,
    line_number: usize = 1,

    fn take(self: *Source) ![]const u8 {
        const line = literal.nextLine(&self.remaining) orelse return error.MalformedGitOutput;
        self.line_number += 1;
        return line;
    }
};

const Results = struct {
    allocator: std.mem.Allocator,
    query: []const u8,
    matches: std.ArrayList(model.FileSearchMatch) = .empty,
    count: usize = 0,

    fn appendLine(self: *Results, source: *Source) !void {
        const number = source.line_number;
        const text = try source.take();
        const count = std.mem.count(u8, text, self.query);
        if (count == 0) return;

        try self.matches.append(self.allocator, .{
            .lineNumber = number,
            .side = source.side,
            .spans = try literal.spans(self.allocator, text, self.query, count),
        });
        self.count += count;
    }

    fn appendFile(self: *Results, contents: []const u8, side: model.TextSearchSide) !void {
        var source: Source = .{ .remaining = contents, .side = side };
        while (source.remaining.len != 0) try self.appendLine(&source);
    }

    fn appendDiff(self: *Results, old_text: []const u8, new_text: []const u8, hunks: []const u8) !void {
        var old: Source = .{ .remaining = old_text, .side = .old };
        var new: Source = .{ .remaining = new_text, .side = .new };
        var changes = patch.ChangeIterator.init(hunks);
        while (try changes.next()) |change| {
            if (old.line_number > change.old.start or new.line_number > change.new.start) return error.MalformedGitOutput;
            while (old.line_number < change.old.start) _ = try old.take();
            while (new.line_number < change.new.start) try self.appendLine(&new);
            // Each pair occupies one split row. Extra lines occupy rows of their own.
            for (0..@max(change.old.count, change.new.count)) |row| {
                if (row < change.old.count) try self.appendLine(&old);
                if (row < change.new.count) try self.appendLine(&new);
            }
        }
        while (new.remaining.len != 0) try self.appendLine(&new);
    }
};

test "single-file search uses case-sensitive literal UTF-16 spans" {
    var provider: LiteralFileSearchProvider = .{ .allocator = std.testing.allocator };
    const result = try provider.interface().search(std.testing.io, .{ .file = .{ .file = .{
        .name = "text",
        .contents = "😀Alpha Alpha alpha\r\nnext Alpha",
    } } }, "Alpha");
    defer result.deinit();
    try std.testing.expectEqual(@as(usize, 3), result.count);
    try std.testing.expectEqual(@as(usize, 2), result.matches.len);
    try std.testing.expectEqualSlices(model.TextSearchSpan, &.{ .{ .start = 2, .end = 7 }, .{ .start = 8, .end = 13 } }, result.matches[0].spans);
    try std.testing.expectEqual(@as(usize, 2), result.matches[1].lineNumber);
}

test "single-file search orders split rows and includes collapsed text once" {
    const old = "old";
    const new = "renamed";
    const content: model.FileContent = .{ .diff = .{
        .oldFile = .{ .name = old, .contents = "find first\nempty\nfind old 1\nfind old 2\nfind tail\n" },
        .newFile = .{ .name = new, .contents = "find first\nempty\nfind new 1\nfind new 2\nfind new 3\nfind tail\n" },
        .patchHunks = "@@ -3,2 +3,3 @@\n-find old 1\n-find old 2\n+find new 1\n+find new 2\n+find new 3\n",
    } };
    var provider: LiteralFileSearchProvider = .{ .allocator = std.testing.allocator };
    const result = try provider.interface().search(std.testing.io, content, "find");
    defer result.deinit();
    try std.testing.expectEqual(@as(usize, 7), result.count);
    const expected_lines = [_]usize{ 1, 3, 3, 4, 4, 5, 6 };
    const expected_sides = [_]model.TextSearchSide{ .new, .old, .new, .old, .new, .new, .new };
    for (result.matches, expected_lines, expected_sides) |match, line, side| {
        try std.testing.expectEqual(line, match.lineNumber);
        try std.testing.expectEqual(side, match.side);
    }
}

test "single-file search handles one-sided files and zero-count hunk boundaries" {
    const deleted: model.FileContent = .{ .diff = .{
        .oldFile = .{ .name = "deleted", .contents = "same same\n" },
        .newFile = null,
    } };
    var provider: LiteralFileSearchProvider = .{ .allocator = std.testing.allocator };
    const removed = try provider.interface().search(std.testing.io, deleted, "same");
    defer removed.deinit();
    try std.testing.expectEqual(@as(usize, 2), removed.count);
    try std.testing.expectEqual(model.TextSearchSide.old, removed.matches[0].side);

    const edited: model.FileContent = .{ .diff = .{
        .oldFile = .{ .name = "file", .contents = "same\nold\nsame\n" },
        .newFile = .{ .name = "file", .contents = "same new\nsame\nsame\n" },
        .patchHunks = "@@ -0,0 +1 @@\n+same new\n@@ -2 +2,0 @@\n-old\n",
    } };
    const result = try provider.interface().search(std.testing.io, edited, "same");
    defer result.deinit();
    try std.testing.expectEqual(@as(usize, 3), result.count);
    for (result.matches, 1..) |match, line| {
        try std.testing.expectEqual(line, match.lineNumber);
        try std.testing.expectEqual(model.TextSearchSide.new, match.side);
    }
}

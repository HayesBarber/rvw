const std = @import("std");
const model = @import("../../app/model.zig");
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
                if (diff.oldFile) |file| try results.appendFile(file.contents, .old);
                if (diff.newFile) |file| try results.appendFile(file.contents, .new);
            },
            .unavailable => unreachable,
        }
        return .{ .matches = results.matches.items, .arena = arena };
    }
};

const Results = struct {
    allocator: std.mem.Allocator,
    query: []const u8,
    matches: std.ArrayList(model.FileSearchMatch) = .empty,

    fn appendFile(self: *Results, contents: []const u8, side: model.TextSearchSide) !void {
        var remaining = contents;
        var line_number: usize = 0;
        while (literal.nextLine(&remaining)) |text| {
            line_number += 1;
            const count = std.mem.count(u8, text, self.query);
            if (count == 0) continue;
            try self.matches.append(self.allocator, .{
                .lineNumber = line_number,
                .side = side,
                .spans = try literal.spans(self.allocator, text, self.query, count),
            });
        }
    }
};

test "single-file search uses case-sensitive literal UTF-16 spans" {
    var provider: LiteralFileSearchProvider = .{ .allocator = std.testing.allocator };
    const result = try provider.interface().search(std.testing.io, .{ .file = .{ .file = .{
        .name = "text",
        .contents = "😀Alpha Alpha alpha\r\nnext Alpha",
    } } }, "Alpha");
    defer result.deinit();
    try std.testing.expectEqual(@as(usize, 2), result.matches.len);
    try std.testing.expectEqualSlices(model.TextSearchSpan, &.{ .{ .start = 2, .end = 7 }, .{ .start = 8, .end = 13 } }, result.matches[0].spans);
    try std.testing.expectEqual(@as(usize, 2), result.matches[1].lineNumber);
}

test "single-file search returns both versions in source order without hunks" {
    const old = "old";
    const new = "renamed";
    const content: model.FileContent = .{ .diff = .{
        .oldFile = .{ .name = old, .contents = "find first\nempty\nfind old 1\nfind old 2\nfind tail\n" },
        .newFile = .{ .name = new, .contents = "find first\nempty\nfind new 1\nfind new 2\nfind new 3\nfind tail\n" },
    } };
    var provider: LiteralFileSearchProvider = .{ .allocator = std.testing.allocator };
    const result = try provider.interface().search(std.testing.io, content, "find");
    defer result.deinit();
    const expected_lines = [_]usize{ 1, 3, 4, 5, 1, 3, 4, 5, 6 };
    const expected_sides = [_]model.TextSearchSide{ .old, .old, .old, .old, .new, .new, .new, .new, .new };
    for (result.matches, expected_lines, expected_sides) |match, line, side| {
        try std.testing.expectEqual(line, match.lineNumber);
        try std.testing.expectEqual(side, match.side);
    }
}

test "single-file search handles deleted files" {
    const deleted: model.FileContent = .{ .diff = .{
        .oldFile = .{ .name = "deleted", .contents = "same same\n" },
        .newFile = null,
    } };
    var provider: LiteralFileSearchProvider = .{ .allocator = std.testing.allocator };
    const removed = try provider.interface().search(std.testing.io, deleted, "same");
    defer removed.deinit();
    try std.testing.expectEqual(@as(usize, 2), removed.matches[0].spans.len);
    try std.testing.expectEqual(model.TextSearchSide.old, removed.matches[0].side);
}

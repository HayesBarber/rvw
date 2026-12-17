const std = @import("std");
const model = @import("../../app/model.zig");
const process = @import("process.zig");
const TextSearchProvider = @import("interface.zig").TextSearchProvider;
const utf16Offset = @import("highlight.zig").utf16Offset;

pub const CommitSearchProvider = struct {
    allocator: std.mem.Allocator,
    executable: []const u8,
    target: []const u8,
    files: []const model.FileSummary,
    contents: []const model.FileContent,
    output_limit: usize = process.maximum_output_size,
    match_limit: usize = process.maximum_matches,

    pub fn interface(self: *CommitSearchProvider) TextSearchProvider {
        return .{ .context = self, .vtable = &.{ .search = search } };
    }

    fn search(context: *anyopaque, io: std.Io, directory: []const u8, query: []const u8) !model.TextSearchResult {
        const self: *const CommitSearchProvider = @ptrCast(@alignCast(context));
        const attr_source = try std.fmt.allocPrint(self.allocator, "--attr-source={s}", .{self.target});
        defer self.allocator.free(attr_source);
        const output = process.run(self.allocator, io, directory, &.{
            self.executable, attr_source,               "grep",        "--no-color", "--no-heading", "--no-break",
            "--no-column",   "--no-recurse-submodules", "--full-name", "-I",         "-n",           "-z",
            "-F",            "-e",                      query,         self.target,  "--",
        }, self.output_limit) catch |err| switch (err) {
            error.SearchUnavailable => return error.CommitSearchUnavailable,
            error.SearchFailed => return error.CommitSearchFailed,
            else => return err,
        };
        defer self.allocator.free(output.bytes);

        var arena = std.heap.ArenaAllocator.init(self.allocator);
        errdefer arena.deinit();
        var results: Results = .{
            .allocator = arena.allocator(),
            .remaining_bytes = self.output_limit,
            .match_limit = self.match_limit,
        };
        try self.appendTarget(&results, output, query);
        if (!results.truncated) try self.appendRemoved(&results, query);
        const matches = try results.matches.toOwnedSlice(results.allocator);
        return .{ .matches = matches, .truncated = results.truncated, .arena = arena };
    }

    fn appendTarget(self: *const CommitSearchProvider, results: *Results, output: process.Output, query: []const u8) !void {
        var records = output.bytes;
        while (records.len != 0) {
            const name = takeField(&records, 0) orelse break;
            const number = takeField(&records, 0) orelse break;
            const line = takeField(&records, '\n') orelse break;
            if (!std.mem.startsWith(u8, name, self.target) or name.len <= self.target.len + 1 or name[self.target.len] != ':') {
                return error.CommitSearchFailed;
            }
            const path = name[self.target.len + 1 ..];
            const line_number = std.fmt.parseInt(usize, number, 10) catch return error.CommitSearchFailed;
            if (line_number == 0 or std.fs.path.isAbsolute(path)) return error.CommitSearchFailed;
            if (!std.unicode.utf8ValidateSlice(path) or !std.unicode.utf8ValidateSlice(line) or std.mem.indexOfScalar(u8, line, 0) != null) continue;
            try results.append(path, line_number, withoutCr(line), query, .new);
            if (results.truncated) return;
        } else {
            results.truncated = output.truncated;
            return;
        }
        if (!output.truncated) return error.CommitSearchFailed;
        results.truncated = true;
    }

    fn appendRemoved(self: *const CommitSearchProvider, results: *Results, query: []const u8) !void {
        for (self.files, self.contents) |file, content| {
            if (content != .diff or content.diff.deleted_lines.len == 0) continue;
            var remaining: ?[]const u8 = content.diff.oldFile.?.contents;
            var line_number: usize = 1;
            for (content.diff.deleted_lines) |range| {
                while (line_number < range.start) : (line_number += 1) _ = nextLine(&remaining) orelse return error.CommitSearchFailed;
                for (0..range.count) |_| {
                    const line = nextLine(&remaining) orelse return error.CommitSearchFailed;
                    try results.append(file.path, line_number, line, query, .old);
                    if (results.truncated) return;
                    line_number += 1;
                }
            }
        }
    }
};

const Results = struct {
    allocator: std.mem.Allocator,
    match_limit: usize,
    remaining_bytes: usize,
    matches: std.ArrayList(model.TextSearchMatch) = .empty,
    truncated: bool = false,

    fn append(self: *Results, path: []const u8, number: usize, line: []const u8, query: []const u8, side: @FieldType(model.TextSearchMatch, "side")) !void {
        const count = std.mem.count(u8, line, query);
        if (count == 0) return;
        const cost = @sizeOf(model.TextSearchMatch) + @sizeOf(model.TextSearchSpan) * count + path.len + line.len;
        if (self.matches.items.len == self.match_limit or cost > self.remaining_bytes) {
            self.truncated = true;
            return;
        }
        self.remaining_bytes -= cost;
        const spans = try self.allocator.alloc(model.TextSearchSpan, count);
        const width = try utf16Offset(query, query.len);
        var byte_offset: usize = 0;
        var utf16_offset: usize = 0;
        for (spans) |*span| {
            const start = std.mem.indexOfPos(u8, line, byte_offset, query).?;
            utf16_offset += try utf16Offset(line[byte_offset..start], start - byte_offset);
            span.* = .{ .start = utf16_offset, .end = utf16_offset + width };
            utf16_offset += width;
            byte_offset = start + query.len;
        }
        try self.matches.append(self.allocator, .{
            .path = try self.allocator.dupe(u8, path),
            .lineNumber = number,
            .lineText = try self.allocator.dupe(u8, line),
            .spans = spans,
            .side = side,
        });
    }
};

fn takeField(bytes: *[]const u8, delimiter: u8) ?[]const u8 {
    const end = std.mem.indexOfScalar(u8, bytes.*, delimiter) orelse return null;
    const field = bytes.*[0..end];
    bytes.* = bytes.*[end + 1 ..];
    return field;
}

fn nextLine(remaining: *?[]const u8) ?[]const u8 {
    var bytes = remaining.* orelse return null;
    if (bytes.len == 0) return null;
    if (takeField(&bytes, '\n')) |line| {
        remaining.* = bytes;
        return withoutCr(line);
    }
    remaining.* = null;
    return bytes;
}

fn withoutCr(line: []const u8) []const u8 {
    return if (std.mem.endsWith(u8, line, "\r")) line[0 .. line.len - 1] else line;
}

test "commit search uses the selected Git and finds target and removed lines independently of checkout" {
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var repo = try @import("../../testing/repository.zig").Repository.init(allocator);
    defer repo.deinit();
    try repo.write(".gitattributes", "");
    try repo.write(".hidden\nname", "😀[x][x]\r\n");
    try repo.write("edited", "start\n[x]\nkeep\n[x]\nend\n");
    try repo.write("deleted", "deleted [x]");
    try repo.commit("base");
    try repo.write("edited", "start\n[x]\nkeep\nend\n");
    try repo.temporary.dir.deleteFile(io, "deleted");
    try repo.commit("target");
    try repo.git(&.{ "branch", "target" });
    try repo.git(&.{ "checkout", "--quiet", "--detach", "HEAD~1" });
    try repo.write(".gitattributes", "* -diff\n");
    try repo.write(".gitignore", "ignored\n.hidden*\n");
    try repo.write("ignored", "ignored [x]\n");
    try repo.write("edited", "local edit [x]\n");
    const executable = try repo.writeExecutable(".git/git wrapper",
        \\#!/bin/sh
        \\printf '%s\n' "$*" >> "$0.calls"
        \\exec git "$@"
    );
    defer allocator.free(executable);
    var provider = try @import("../diff/git.zig").GitProvider.init(allocator, io, repo.root, "HEAD..target", null, executable);
    defer provider.deinit();
    var search_provider: CommitSearchProvider = .{
        .allocator = allocator,
        .executable = executable,
        .target = provider.target_commit.?,
        .files = provider.overview.files,
        .contents = provider.file_contents,
    };
    const result = try search_provider.interface().search(io, provider.repository_root, "[x]");
    defer result.deinit();
    try std.testing.expect(!result.truncated);
    try std.testing.expectEqual(@as(usize, 4), result.matches.len);
    const hidden = result.matches[0];
    try std.testing.expectEqualStrings(".hidden\nname", hidden.path);
    try std.testing.expectEqualStrings("😀[x][x]", hidden.lineText);
    try std.testing.expectEqualSlices(model.TextSearchSpan, &.{
        .{ .start = 2, .end = 5 },
        .{ .start = 5, .end = 8 },
    }, hidden.spans);
    try std.testing.expectEqualStrings("edited", result.matches[1].path);
    try std.testing.expectEqual(@as(usize, 2), result.matches[1].lineNumber);
    try std.testing.expect(result.matches[1].side == .new);
    try std.testing.expectEqualStrings("deleted", result.matches[2].path);
    try std.testing.expectEqualStrings("deleted [x]", result.matches[2].lineText);
    try std.testing.expect(result.matches[2].side == .old);
    try std.testing.expectEqualStrings("edited", result.matches[3].path);
    try std.testing.expectEqual(@as(usize, 4), result.matches[3].lineNumber);
    try std.testing.expect(result.matches[3].side == .old);
    const calls = try repo.temporary.dir.readFileAlloc(io, ".git/git wrapper.calls", allocator, .limited(8192));
    defer allocator.free(calls);
    try std.testing.expect(std.mem.indexOf(u8, calls, " grep ") != null);
}

test "commit search reports partial records and match limits" {
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var repo = try @import("../../testing/repository.zig").Repository.init(allocator);
    defer repo.deinit();
    try repo.write("a", "hit\nhit\n");
    try repo.write("z\nlong-name", "hit\n");
    try repo.commit("target");
    const target = try repo.revision("HEAD");
    defer allocator.free(target);
    var search_provider: CommitSearchProvider = .{
        .allocator = allocator,
        .executable = "git",
        .target = target,
        .files = &.{},
        .contents = &.{},
        .match_limit = 1,
    };
    const searcher = search_provider.interface();
    const limited = try searcher.search(io, repo.root, "hit");
    defer limited.deinit();
    try std.testing.expect(limited.truncated);
    try std.testing.expectEqual(@as(usize, 1), limited.matches.len);
    search_provider.output_limit = 12;
    const partial = try searcher.search(io, repo.root, "hit");
    defer partial.deinit();
    try std.testing.expect(partial.truncated);
    try std.testing.expectEqual(@as(usize, 0), partial.matches.len);
    const empty = try searcher.search(io, repo.root, "absent");
    defer empty.deinit();
    try std.testing.expect(!empty.truncated);
    try std.testing.expectEqual(@as(usize, 0), empty.matches.len);
}

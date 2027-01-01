const std = @import("std");
const Source = @import("launch.zig").Source;
const compactRevision = @import("../util/revision.zig").compactRevision;

pub fn reportLaunch(result: anyerror!void, writer: *std.Io.Writer, directory: []const u8, source: Source, range: ?[]const u8) !void {
    try result;
    // macOS accepted the request. A retry could open a second window.
    printSummary(writer, directory, source, range) catch {
        // Discard pending bytes so the root command does not retry the failed write.
        writer.end = 0;
        std.log.warn("unable to write launch summary", .{});
    };
}

fn printSummary(writer: *std.Io.Writer, directory: []const u8, source: Source, range: ?[]const u8) !void {
    try writeSummary(writer, directory, source, range);
    try writer.flush();
}

fn writeSummary(writer: *std.Io.Writer, directory: []const u8, source: Source, range: ?[]const u8) !void {
    if (source == .interactive) {
        return writer.print("rvw: Launched review source picker\nRepository: {s}\n", .{directory});
    }
    try writer.writeAll("rvw: Launched review window");
    if (source == .pr) try writer.print(" for PR #{d}", .{source.pr});
    try writer.print("\nRepository: {s}\n", .{directory});
    const comparison = range orelse return writer.writeAll("Base:       HEAD\nTarget:     Worktree\n");
    if (std.mem.cut(u8, comparison, "..")) |parts| {
        const base, const right = parts;
        const target = std.mem.trimStart(u8, right, ".");
        if (base.len != 0 and target.len != 0) {
            if (source == .pr or source == .last_commit) {
                return writer.print("Base:       {s}\nTarget:     {s}\n", .{ compactRevision(base), compactRevision(target) });
            }
            return writer.print("Base:       {s}\nTarget:     {s}\n", .{ base, target });
        }
    }
    try writer.print("Range:      {s}\n", .{comparison});
}

test "launch summary uses the comparison sent to the app" {
    const normalized = (try @import("range.zig").normalize(std.testing.allocator, "https://github.com/a/b/compare/main...feature%2Flogin")).?;
    defer std.testing.allocator.free(normalized);
    const header = "rvw: Launched review window\nRepository: /repo\n";
    const refs = header ++ "Base:       main\nTarget:     feature/login\n";
    const base = "31bb279225f7ec14eac87209cc4fc7523484165a";
    const target = "afab7ba2015f1ba9f9734bdbf0a554f909a5c552";
    const range = base ++ ".." ++ target;
    const ids = "Base:       31bb279\nTarget:     afab7ba\n";
    const cases = [_]struct { Source, ?[]const u8, []const u8 }{
        .{ .worktree, null, header ++ "Base:       HEAD\nTarget:     Worktree\n" },
        .{ .interactive, null, "rvw: Launched review source picker\nRepository: /repo\n" },
        .{ .{ .range = normalized }, normalized, refs },
        .{ .{ .range = "main..feature/login" }, "main..feature/login", refs },
        .{ .{ .range = range }, range, header ++ "Base:       " ++ base ++ "\nTarget:     " ++ target ++ "\n" },
        .{ .last_commit, range, header ++ ids },
        .{ .{ .pr = 340 }, range, "rvw: Launched review window for PR #340\nRepository: /repo\n" ++ ids },
        .{ .{ .range = "..HEAD" }, "..HEAD", header ++ "Range:      ..HEAD\n" },
        .{ .{ .range = "main.." }, "main..", header ++ "Range:      main..\n" },
    };
    for (cases) |case| {
        var buffer: [256]u8 = undefined;
        var writer = std.Io.Writer.fixed(&buffer);
        try writeSummary(&writer, "/repo", case[0], case[1]);
        try std.testing.expectEqualStrings(case[2], writer.buffered());
    }
}

test "launch result controls success even if stdout fails" {
    var buffer: [8]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try std.testing.expectError(error.LaunchFailed, reportLaunch(error.LaunchFailed, &writer, "/repo", .worktree, null));
    try std.testing.expectEqual(0, writer.buffered().len);
    try reportLaunch({}, &writer, "/repo", .worktree, null);
    try std.testing.expectEqual(0, writer.buffered().len);
}

test "redirect launch output to a file" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const io = std.testing.io;
    const file = try tmp.dir.createFile(io, "summary", .{});
    defer file.close(io);
    var buffer: [256]u8 = undefined;
    var output = std.Io.File.Writer.init(file, io, &buffer);
    try reportLaunch({}, &output.interface, "/repo", .interactive, null);
    const contents = try tmp.dir.readFile(io, "summary", &buffer);
    try std.testing.expectEqualStrings("rvw: Launched review source picker\nRepository: /repo\n", contents);
}

const std = @import("std");
const model = @import("../../../app/model.zig");
const process = @import("../../../util/git_process.zig");

const diff_options = [_][]const u8{
    "--no-ext-diff", "--no-textconv",            "--no-color",               "--text",                       "--word-diff=none",
    "--unified=4",   "--output-indicator-new=+", "--output-indicator-old=-", "--output-indicator-context= ",
};

pub fn load(
    allocator: std.mem.Allocator,
    io: std.Io,
    root: []const u8,
    executable: []const u8,
    old_object: []const u8,
    new_object: []const u8,
) ![]const u8 {
    // The raw metadata identifies the exact blobs even when the path was renamed.
    const output = try process.run(allocator, io, &([_][]const u8{
        executable, "--no-optional-locks", "-C", root, "-c", "diff.suppressBlankEmpty=false", "diff",
    } ++ diff_options ++ [_][]const u8{ old_object, new_object, "--" }), process.maximum_metadata_size);
    return patchBody(output);
}

/// Git needs two paths for --no-index. Use the captured bytes for both paths
/// because a worktree edit can occur after the review loads.
pub fn fromCapturedText(
    allocator: std.mem.Allocator,
    io: std.Io,
    root: []const u8,
    executable: []const u8,
    old: []const u8,
    new: []const u8,
) ![]const u8 {
    // A private directory keeps the temporary source copies out of the worktree.
    const temporary_root = std.mem.span(std.c.getenv("TMPDIR") orelse "/tmp");
    var parent = try std.Io.Dir.cwd().openDir(io, temporary_root, .{});
    defer parent.close(io);
    var random: u128 = undefined;
    io.random(std.mem.asBytes(&random));
    const prefix = "rvw-diff-";
    var name: [prefix.len + 32]u8 = undefined;
    name[0..prefix.len].* = prefix.*;
    name[prefix.len..].* = std.fmt.hex(random);
    try parent.createDir(io, &name, .fromMode(0o700));
    defer parent.deleteTree(io, &name) catch {};
    var directory = try parent.openDir(io, &name, .{});
    defer directory.close(io);
    try directory.writeFile(io, .{ .sub_path = "old", .data = old });
    try directory.writeFile(io, .{ .sub_path = "new", .data = new });

    var temporary = std.heap.ArenaAllocator.init(allocator);
    defer temporary.deinit();
    const scratch = temporary.allocator();
    const path = try directory.realPathFileAlloc(io, ".", scratch);
    const old_path = try std.fs.path.join(scratch, &.{ path, "old" });
    const new_path = try std.fs.path.join(scratch, &.{ path, "new" });
    const result = try process.runResult(scratch, io, &([_][]const u8{
        executable, "--no-optional-locks", "-C", root, "-c", "diff.suppressBlankEmpty=false", "diff", "--no-index",
    } ++ diff_options ++ [_][]const u8{ "--", old_path, new_path }), process.maximum_metadata_size);
    // A difference is Git's successful result for two distinct inputs.
    if (result.term != .exited or result.term.exited != 1) return error.GitCommandFailed;
    return allocator.dupe(u8, try patchBody(result.stdout));
}

fn patchBody(output: []const u8) ![]const u8 {
    const header_end = std.mem.indexOf(u8, output, "\n@@ -") orelse return error.MalformedGitOutput;
    return output[header_end + 1 ..];
}

/// Provide an expandable context row for a diff that has no text changes.
pub fn contextHunk(allocator: std.mem.Allocator, text: []const u8) ![]const u8 {
    const newline = std.mem.indexOfScalar(u8, text, '\n');
    const line = text[0 .. newline orelse text.len];
    const suffix = if (newline == null) "\\ No newline at end of file\n" else "";
    return std.fmt.allocPrint(allocator, "@@ -1 +1 @@\n {s}\n{s}", .{ line, suffix });
}

pub fn deletions(allocator: std.mem.Allocator, hunks: []const u8) ![]const model.DeletedLineRange {
    var ranges: std.ArrayList(model.DeletedLineRange) = .empty;
    errdefer ranges.deinit(allocator);
    var changes = ChangeIterator.init(hunks);
    while (try changes.next()) |change| {
        if (change.old.count != 0) try ranges.append(allocator, change.old);
    }
    return ranges.toOwnedSlice(allocator);
}

pub const Change = struct {
    old: model.DeletedLineRange,
    new: model.DeletedLineRange,
};

/// Return each block of removed and added lines in the patch. The split viewer
/// pairs the first removal with the first addition, then the second pair, etc.
/// Search uses this order to visit both sides and count unchanged lines once.
pub const ChangeIterator = struct {
    lines: std.mem.SplitIterator(u8, .scalar),
    old_line: usize = 0,
    new_line: usize = 0,

    pub fn init(hunks: []const u8) ChangeIterator {
        return .{ .lines = std.mem.splitScalar(u8, hunks, '\n') };
    }

    pub fn next(self: *ChangeIterator) !?Change {
        var change: ?Change = null;
        while (self.lines.peek()) |line| {
            if (line.len == 0) {
                _ = self.lines.next();
                if (self.lines.peek() != null) return error.MalformedGitOutput;
                break;
            }
            switch (line[0]) {
                '-', '+', '\\' => {},
                else => if (change) |block| return block,
            }
            _ = self.lines.next();
            switch (line[0]) {
                '@' => {
                    if (!std.mem.startsWith(u8, line, "@@ -")) return error.MalformedGitOutput;
                    var fields = std.mem.tokenizeScalar(u8, line[3..], ' ');
                    self.old_line = try hunkStart(fields.next() orelse return error.MalformedGitOutput, '-');
                    self.new_line = try hunkStart(fields.next() orelse return error.MalformedGitOutput, '+');
                },
                '-', '+' => {
                    if (self.old_line == 0 or self.new_line == 0) return error.MalformedGitOutput;
                    if (change == null) change = .{
                        .old = .{ .start = self.old_line, .count = 0 },
                        .new = .{ .start = self.new_line, .count = 0 },
                    };
                    if (line[0] == '-') {
                        change.?.old.count += 1;
                        self.old_line += 1;
                    } else {
                        change.?.new.count += 1;
                        self.new_line += 1;
                    }
                },
                ' ' => {
                    self.old_line += 1;
                    self.new_line += 1;
                },
                '\\' => {},
                else => return error.MalformedGitOutput,
            }
        }
        return change;
    }

    fn hunkStart(field: []const u8, sign: u8) !usize {
        if (field.len < 2 or field[0] != sign) return error.MalformedGitOutput;
        var parts = std.mem.splitScalar(u8, field[1..], ',');
        const start = std.fmt.parseInt(usize, parts.next().?, 10) catch return error.MalformedGitOutput;
        const count = if (parts.next()) |value|
            std.fmt.parseInt(usize, value, 10) catch return error.MalformedGitOutput
        else
            1;
        // An empty range names the line before the insertion or deletion.
        return start + @intFromBool(count == 0);
    }
};

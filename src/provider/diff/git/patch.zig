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
    const configured = std.mem.span(std.c.getenv("TMPDIR") orelse "/tmp");
    const temporary_root = if (std.fs.path.isAbsolute(configured)) configured else "/tmp";
    var parent = try std.Io.Dir.openDirAbsolute(io, temporary_root, .{});
    defer parent.close(io);
    const diff: CapturedDiff = .{ .root = root, .executable = executable, .old = old, .new = new };
    return diff.run(allocator, io, parent);
}

const CapturedDiff = struct {
    root: []const u8,
    executable: []const u8,
    old: []const u8,
    new: []const u8,

    fn run(self: CapturedDiff, allocator: std.mem.Allocator, io: std.Io, parent: std.Io.Dir) ![]const u8 {
        var temporary = std.heap.ArenaAllocator.init(allocator);
        defer temporary.deinit();
        var random: u128 = undefined;
        io.random(std.mem.asBytes(&random));
        const prefix = "rvw-diff-";
        var name: [prefix.len + 32]u8 = undefined;
        name[0..prefix.len].* = prefix.*;
        name[prefix.len..].* = std.fmt.hex(random);
        try parent.createDir(io, &name, .fromMode(0o700));

        // Keep the error union intact until cleanup has run, even if a write,
        // process launch, or Git operation failed.
        const hunks = self.compare(temporary.allocator(), io, parent, &name);
        {
            const previous = io.swapCancelProtection(.blocked);
            defer _ = io.swapCancelProtection(previous);
            parent.deleteTree(io, &name) catch |err| {
                std.log.warn("Cannot remove temporary diff directory {s}: {t}", .{ &name, err });
                return error.DiffCleanupFailed;
            };
        }
        return allocator.dupe(u8, try hunks);
    }

    fn compare(self: CapturedDiff, scratch: std.mem.Allocator, io: std.Io, parent: std.Io.Dir, name: []const u8) ![]const u8 {
        var directory = try parent.openDir(io, name, .{ .follow_symlinks = false });
        defer directory.close(io);
        const flags: std.Io.Dir.CreateFileOptions = .{ .exclusive = true, .permissions = .fromMode(0o600) };
        try directory.writeFile(io, .{ .sub_path = "old", .data = self.old, .flags = flags });
        try directory.writeFile(io, .{ .sub_path = "new", .data = self.new, .flags = flags });

        const path = try directory.realPathFileAlloc(io, ".", scratch);
        const old_path = try std.fs.path.join(scratch, &.{ path, "old" });
        const new_path = try std.fs.path.join(scratch, &.{ path, "new" });
        const result = try process.runResult(scratch, io, &([_][]const u8{
            self.executable, "--no-optional-locks", "-C", self.root, "-c", "diff.suppressBlankEmpty=false", "diff", "--no-index",
        } ++ diff_options ++ [_][]const u8{ "--", old_path, new_path }), process.maximum_metadata_size);
        // A difference is Git's successful result for two distinct inputs.
        if (result.term != .exited or result.term.exited != 1) return error.GitCommandFailed;
        return patchBody(result.stdout);
    }
};

test "captured diff removes its private directory on success and on failure" {
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var parent = std.testing.tmpDir(.{ .iterate = true });
    defer parent.cleanup();
    const root = try parent.dir.realPathFileAlloc(io, ".", allocator);
    defer allocator.free(root);
    var diff: CapturedDiff = .{ .root = root, .executable = "git", .old = "before\n", .new = "after\n" };
    const hunks = try diff.run(allocator, io, parent.dir);
    defer allocator.free(hunks);
    try std.testing.expect(std.mem.indexOf(u8, hunks, "-before\n+after\n") != null);
    var entries = parent.dir.iterate();
    try std.testing.expect(try entries.next(io) == null);

    // Simulate cancellation after the first copy is on disk.
    var canceled_io = io;
    var vtable = io.vtable.*;
    vtable.dirCreateFile = struct {
        fn cancelSecondWrite(userdata: ?*anyopaque, directory: std.Io.Dir, path: []const u8, flags: std.Io.Dir.CreateFileOptions) std.Io.File.OpenError!std.Io.File {
            if (std.mem.eql(u8, path, "new")) return error.Canceled;
            return std.testing.io.vtable.dirCreateFile(userdata, directory, path, flags);
        }
    }.cancelSecondWrite;
    canceled_io.vtable = &vtable;
    try std.testing.expectError(error.Canceled, diff.run(allocator, canceled_io, parent.dir));
    entries = parent.dir.iterate();
    try std.testing.expect(try entries.next(io) == null);

    diff.root = "/rvw-missing-directory";
    try std.testing.expectError(error.GitCommandFailed, diff.run(allocator, io, parent.dir));
    entries = parent.dir.iterate();
    try std.testing.expect(try entries.next(io) == null);
    diff.root = root;
    diff.executable = "/rvw-missing-git";
    try std.testing.expectError(error.GitNotFound, diff.run(allocator, io, parent.dir));
    entries = parent.dir.iterate();
    try std.testing.expect(try entries.next(io) == null);

    var failing = std.testing.FailingAllocator.init(allocator, .{ .fail_index = 0 });
    try std.testing.expectError(error.OutOfMemory, diff.run(failing.allocator(), io, parent.dir));
    entries = parent.dir.iterate();
    try std.testing.expect(try entries.next(io) == null);
}

test "captured diff reports a cleanup failure" {
    const allocator = std.testing.allocator;
    var parent = std.testing.tmpDir(.{});
    defer parent.cleanup();
    const root = try parent.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(root);
    var io = std.testing.io;
    var vtable = io.vtable.*;
    vtable.dirDeleteFile = struct {
        fn refuseDelete(_: ?*anyopaque, _: std.Io.Dir, _: []const u8) std.Io.Dir.DeleteFileError!void {
            return error.AccessDenied;
        }
    }.refuseDelete;
    io.vtable = &vtable;
    const diff: CapturedDiff = .{ .root = root, .executable = "git", .old = "before\n", .new = "after\n" };
    try std.testing.expectError(error.DiffCleanupFailed, diff.run(allocator, io, parent.dir));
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

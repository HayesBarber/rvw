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

pub fn deletions(allocator: std.mem.Allocator, hunks: []const u8) ![]const model.DeletedLineRange {
    var ranges: std.ArrayList(model.DeletedLineRange) = .empty;
    errdefer ranges.deinit(allocator);
    var old_line: usize = 0;
    var lines = std.mem.splitScalar(u8, hunks, '\n');
    while (lines.next()) |line| {
        if (line.len == 0 and lines.peek() == null) break;
        if (line.len == 0) return error.MalformedGitOutput;
        switch (line[0]) {
            '@' => {
                if (!std.mem.startsWith(u8, line, "@@ -")) return error.MalformedGitOutput;
                const end = std.mem.indexOfAny(u8, line[4..], ", ") orelse return error.MalformedGitOutput;
                old_line = std.fmt.parseInt(usize, line[4..][0..end], 10) catch return error.MalformedGitOutput;
            },
            '-' => {
                if (old_line == 0) return error.MalformedGitOutput;
                if (ranges.items.len > 0 and ranges.items[ranges.items.len - 1].start + ranges.items[ranges.items.len - 1].count == old_line) {
                    ranges.items[ranges.items.len - 1].count += 1;
                } else {
                    try ranges.append(allocator, .{ .start = old_line, .count = 1 });
                }
                old_line += 1;
            },
            ' ' => old_line += 1,
            '+', '\\' => {},
            else => return error.MalformedGitOutput,
        }
    }
    return ranges.toOwnedSlice(allocator);
}

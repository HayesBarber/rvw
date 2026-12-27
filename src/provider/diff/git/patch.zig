const std = @import("std");
const model = @import("../../../app/model.zig");
const process = @import("../../../util/git_process.zig");

pub fn load(
    allocator: std.mem.Allocator,
    io: std.Io,
    root: []const u8,
    executable: []const u8,
    old_object: []const u8,
    new_object: []const u8,
) ![]const u8 {
    // The raw metadata identifies the exact blobs even when the path was renamed.
    const output = try process.run(allocator, io, &.{
        executable,    "--no-optional-locks",      "-C",                       root,                           "-c",       "diff.suppressBlankEmpty=false",
        "diff",        "--no-ext-diff",            "--no-textconv",            "--no-color",                   "--text",   "--word-diff=none",
        "--unified=4", "--output-indicator-new=+", "--output-indicator-old=-", "--output-indicator-context= ", old_object, new_object,
        "--",
    }, process.maximum_metadata_size);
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

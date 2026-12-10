const std = @import("std");
const comment_types = @import("../config/comment_types.zig");
const model = @import("../app/model.zig");

const Allocator = std.mem.Allocator;

const LocationComment = struct {
    comment: model.Comment,
    index: usize,
};

pub const ReviewSource = struct {
    repository_name: []const u8,
    source_label: []const u8,
};

/// Serializes review comments as a deterministic Markdown list.
///
/// Review comments are emitted first in their original order under an H2. File
/// and line comments follow the explicit file tree order provided by the caller
/// under their own H2. When a source is supplied, an H1 names the repository and
/// source before the intro. Supplied type descriptions add a "Comment Types"
/// section before the comment sections. The caller owns the returned memory.
pub fn serialize(
    allocator: Allocator,
    comments: []const model.Comment,
    intro: []const u8,
    outro: []const u8,
    source: ?ReviewSource,
    file_order: []const []const u8,
    type_descriptions: []const comment_types.Description,
) ![]u8 {
    var review_comments: std.ArrayList(model.Comment) = .empty;
    defer review_comments.deinit(allocator);
    var location_comments: std.ArrayList(LocationComment) = .empty;
    defer location_comments.deinit(allocator);
    for (comments, 0..) |comment, index| {
        switch (comment.target) {
            .review => try review_comments.append(allocator, comment),
            .file, .line => try location_comments.append(allocator, .{ .comment = comment, .index = index }),
        }
    }
    const sort_context: LocationSortContext = .{ .file_order = file_order };
    std.mem.sort(LocationComment, location_comments.items, sort_context, locationLessThan);

    var output: std.Io.Writer.Allocating = .init(allocator);
    defer output.deinit();
    const writer = &output.writer;
    const intro_text = std.mem.trim(u8, intro, "\r\n");
    const outro_text = std.mem.trim(u8, outro, "\r\n");

    if (source) |review_source| {
        if (review_source.repository_name.len == 0 or review_source.source_label.len == 0) {
            return error.MissingReviewSource;
        }
        try writeHeading(writer, 1, "Reviewing {s}: {s}", .{ review_source.repository_name, review_source.source_label });
    }

    if (intro_text.len > 0) {
        try writer.writeAll(intro_text);
        try writer.writeAll("\n\n");
    }

    if (try visibleTypeDescriptions(allocator, comments, type_descriptions)) |legend| {
        defer allocator.free(legend);
        try writeTypeDescriptions(writer, legend);
    }

    const has_review_comments = review_comments.items.len > 0;
    if (has_review_comments) try writeHeading(writer, 2, "Review comments", .{});
    for (review_comments.items) |comment| try writeComment(writer, comment);
    if (location_comments.items.len > 0) {
        if (has_review_comments) try writer.writeByte('\n');
        try writeHeading(writer, 2, "File and line comments", .{});
    }
    for (location_comments.items) |entry| try writeComment(writer, entry.comment);

    if (outro_text.len > 0) {
        try writer.writeByte('\n');
        try writer.writeAll(outro_text);
        try writer.writeByte('\n');
    }

    return output.toOwnedSlice();
}

fn writeHeading(writer: *std.Io.Writer, level: usize, comptime fmt: []const u8, args: anytype) !void {
    for (0..level) |_| try writer.writeByte('#');
    try writer.writeByte(' ');
    try writer.print(fmt, args);
    try writer.writeAll("\n\n");
}

/// Returns the descriptions that should appear in the legend, in supplied
/// order. Blank, duplicate, and unused types are omitted.
fn visibleTypeDescriptions(
    allocator: Allocator,
    comments: []const model.Comment,
    type_descriptions: []const comment_types.Description,
) !?[]comment_types.Description {
    var visible: std.ArrayList(comment_types.Description) = .empty;
    errdefer visible.deinit(allocator);
    for (type_descriptions) |candidate| {
        const description = std.mem.trim(u8, candidate.description, &std.ascii.whitespace);
        if (description.len == 0) continue;
        var already_listed = false;
        for (visible.items) |listed| {
            if (std.mem.eql(u8, listed.name, candidate.name)) {
                already_listed = true;
                break;
            }
        }
        if (already_listed) continue;
        var used = false;
        for (comments) |comment| {
            if (comment.commentType) |name| {
                if (std.mem.eql(u8, name, candidate.name)) {
                    used = true;
                    break;
                }
            }
        }
        if (used) try visible.append(allocator, .{
            .name = candidate.name,
            .description = description,
        });
    }
    if (visible.items.len == 0) {
        visible.deinit(allocator);
        return null;
    }
    return try visible.toOwnedSlice(allocator);
}

fn writeTypeDescriptions(writer: *std.Io.Writer, entries: []const comment_types.Description) !void {
    try writeHeading(writer, 2, "Comment Types", .{});
    for (entries) |entry| try writeTypeDescription(writer, entry);
    try writer.writeByte('\n');
}

fn writeTypeDescription(writer: *std.Io.Writer, entry: comment_types.Description) !void {
    try writer.writeAll("- [");
    try writeCommentType(writer, entry.name);
    try writer.writeAll("] - ");
    try writer.writeAll(entry.description);
    try writer.writeByte('\n');
}

fn writeComment(writer: *std.Io.Writer, comment: model.Comment) !void {
    try writer.writeAll("- ");
    switch (comment.target) {
        .review => {},
        .file => |target| try writer.writeAll(target.path),
        .line => |target| {
            try writer.print("{s}:{s}:{d}", .{ target.path, @tagName(target.side), target.startLine });
            if (target.endLine != target.startLine) {
                try writer.print("-{d}", .{target.endLine});
            }
        },
    }
    if (comment.target != .review) try writer.writeAll(" - ");
    if (comment.commentType) |comment_type| {
        try writer.writeByte('[');
        try writeCommentType(writer, comment_type);
        try writer.writeAll("] ");
    }
    try writeCommentBody(writer, comment.body);
    try writer.writeByte('\n');
}

fn writeCommentType(writer: *std.Io.Writer, comment_type: []const u8) !void {
    for (comment_type) |character| {
        if (character == '\\' or character == '[' or character == ']') try writer.writeByte('\\');
        try writer.writeByte(character);
    }
}

fn writeCommentBody(writer: *std.Io.Writer, body: []const u8) !void {
    var remaining = body;
    while (std.mem.indexOfScalar(u8, remaining, '\n')) |newline| {
        try writer.writeAll(remaining[0 .. newline + 1]);
        try writer.writeAll("  ");
        remaining = remaining[newline + 1 ..];
    }
    try writer.writeAll(remaining);
}

const LocationSortContext = struct {
    file_order: []const []const u8,
};

fn locationLessThan(context: LocationSortContext, lhs: LocationComment, rhs: LocationComment) bool {
    const left_path = targetPath(lhs.comment.target);
    const right_path = targetPath(rhs.comment.target);
    const left_index = fileOrderIndex(context.file_order, left_path);
    const right_index = fileOrderIndex(context.file_order, right_path);
    if (left_index != right_index) return left_index < right_index;

    const target_order = compareTargets(lhs.comment.target, rhs.comment.target);
    if (target_order != .eq) return target_order == .lt;

    return lhs.index < rhs.index;
}

fn fileOrderIndex(file_order: []const []const u8, path: []const u8) usize {
    for (file_order, 0..) |candidate, index| {
        if (std.mem.eql(u8, candidate, path)) return index;
    }
    return std.math.maxInt(usize);
}

fn targetPath(target: model.CommentTarget) []const u8 {
    return switch (target) {
        .review => "",
        .file => |details| details.path,
        .line => |details| details.path,
    };
}

fn compareTargets(lhs: model.CommentTarget, rhs: model.CommentTarget) std.math.Order {
    return switch (lhs) {
        .review => if (rhs == .review) .eq else .lt,
        .file => switch (rhs) {
            .review => .gt,
            .file => .eq,
            .line => .lt,
        },
        .line => |left| switch (rhs) {
            .review => .gt,
            .file => .gt,
            .line => |right| blk: {
                if (left.startLine != right.startLine) {
                    break :blk if (left.startLine < right.startLine) .lt else .gt;
                }
                if (left.endLine != right.endLine) {
                    break :blk if (left.endLine < right.endLine) .lt else .gt;
                }
                const left_side: u1 = @backingInt(left.side);
                const right_side: u1 = @backingInt(right.side);
                if (left_side != right_side) {
                    break :blk if (left_side < right_side) .lt else .gt;
                }
                break :blk .eq;
            },
        },
    };
}

test "typed and untyped comments retain location and body formatting" {
    const comments = [_]model.Comment{
        .{ .id = "1", .body = "Handle expiry", .commentType = "ISSUE", .target = .{ .line = .{
            .path = "src/auth.zig",
            .side = .new,
            .startLine = 42,
            .endLine = 42,
        } } },
        .{ .id = "2", .body = "Plain", .target = .{ .file = .{ .path = "README.md" } } },
        .{ .id = "3", .body = "Safe", .commentType = "A[B]\\C", .target = .{ .line = .{
            .path = "src/auth.zig",
            .side = .new,
            .startLine = 58,
            .endLine = 61,
        } } },
    };
    const markdown = try serialize(std.testing.allocator, &comments, "", "", null, &.{ "src/auth.zig", "README.md" }, &.{});
    defer std.testing.allocator.free(markdown);
    try std.testing.expectEqualStrings(
        "## File and line comments\n\n- src/auth.zig:new:42 - [ISSUE] Handle expiry\n- src/auth.zig:new:58-61 - [A\\[B\\]\\\\C] Safe\n- README.md - Plain\n",
        markdown,
    );
}

test "line locations include both sides for single lines and ranges with optional types" {
    const cases = [_]struct { target: model.CommentTarget, expected: []const u8 }{
        .{ .target = .{ .line = .{ .path = "a.zig", .side = .old, .startLine = 8, .endLine = 8 } }, .expected = "a.zig:old:8" },
        .{ .target = .{ .line = .{ .path = "a.zig", .side = .new, .startLine = 8, .endLine = 8 } }, .expected = "a.zig:new:8" },
        .{ .target = .{ .line = .{ .path = "a.zig", .side = .old, .startLine = 10, .endLine = 12 } }, .expected = "a.zig:old:10-12" },
        .{ .target = .{ .line = .{ .path = "a.zig", .side = .new, .startLine = 10, .endLine = 12 } }, .expected = "a.zig:new:10-12" },
    };
    const types = [_]?[]const u8{ null, "A[B]\\C" };
    for (cases) |case| {
        for (types) |comment_type| {
            const comments = [_]model.Comment{.{
                .id = "line",
                .target = case.target,
                .commentType = comment_type,
                .body = "First\nSecond",
            }};
            const markdown = try serialize(std.testing.allocator, &comments, "", "", null, &.{"a.zig"}, &.{});
            defer std.testing.allocator.free(markdown);
            const expected = try std.fmt.allocPrint(std.testing.allocator, "## File and line comments\n\n- {s} - {s}First\n  Second\n", .{
                case.expected,
                if (comment_type != null) "[A\\[B\\]\\\\C] " else "",
            });
            defer std.testing.allocator.free(expected);
            try std.testing.expectEqualStrings(expected, markdown);
        }
    }
}

test "unchanged lines and files outside the changeset retain stored sides and order" {
    const comments = [_]model.Comment{
        .{ .id = "new", .body = "New context", .target = .{ .line = .{ .path = "a.zig", .side = .new, .startLine = 8, .endLine = 8 } } },
        .{ .id = "outside", .body = "Outside changeset", .target = .{ .line = .{ .path = "README.md", .side = .new, .startLine = 6, .endLine = 6 } } },
        .{ .id = "old", .body = "Old context", .target = .{ .line = .{ .path = "a.zig", .side = .old, .startLine = 8, .endLine = 8 } } },
    };
    const expected = "## File and line comments\n\n- a.zig:old:8 - Old context\n- a.zig:new:8 - New context\n- README.md:new:6 - Outside changeset\n";
    for (0..2) |_| {
        const markdown = try serialize(std.testing.allocator, &comments, "", "", null, &.{"a.zig"}, &.{});
        defer std.testing.allocator.free(markdown);
        try std.testing.expectEqualStrings(expected, markdown);
    }
}

test "intro and outro surround sorted comments with one blank line" {
    const comments = [_]model.Comment{
        .{ .id = "2", .body = "Second", .target = .{ .file = .{ .path = "b.txt" } } },
        .{ .id = "1", .body = "First", .target = .{ .file = .{ .path = "a.txt" } } },
    };
    const cases = [_]struct { intro: []const u8, outro: []const u8, expected: []const u8 }{
        .{ .intro = "", .outro = "", .expected = "## File and line comments\n\n- a.txt - First\n- b.txt - Second\n" },
        .{ .intro = "Intro", .outro = "", .expected = "Intro\n\n## File and line comments\n\n- a.txt - First\n- b.txt - Second\n" },
        .{ .intro = "", .outro = "Outro", .expected = "## File and line comments\n\n- a.txt - First\n- b.txt - Second\n\nOutro\n" },
        .{ .intro = "First line\nSecond line\n", .outro = "\nLast line\nDone", .expected = "First line\nSecond line\n\n## File and line comments\n\n- a.txt - First\n- b.txt - Second\n\nLast line\nDone\n" },
    };
    for (cases) |case| {
        const markdown = try serialize(std.testing.allocator, &comments, case.intro, case.outro, null, &.{ "a.txt", "b.txt" }, &.{});
        defer std.testing.allocator.free(markdown);
        try std.testing.expectEqualStrings(case.expected, markdown);
    }
}

test "source header precedes intro and sorted comments" {
    const comments = [_]model.Comment{
        .{ .id = "2", .body = "Second", .target = .{ .file = .{ .path = "b.txt" } } },
        .{ .id = "1", .body = "First", .target = .{ .file = .{ .path = "a.txt" } } },
    };
    const markdown = try serialize(std.testing.allocator, &comments, "Intro", "Outro", .{
        .repository_name = "rvw",
        .source_label = "PR #100",
    }, &.{ "a.txt", "b.txt" }, &.{});
    defer std.testing.allocator.free(markdown);
    try std.testing.expectEqualStrings(
        "# Reviewing rvw: PR #100\n\nIntro\n\n## File and line comments\n\n- a.txt - First\n- b.txt - Second\n\nOutro\n",
        markdown,
    );
}

test "review comments precede mixed locations and retain configured text and types" {
    const comments = [_]model.Comment{
        .{ .id = "line", .body = "Line note", .target = .{ .line = .{ .path = "a.txt", .side = .old, .startLine = 2, .endLine = 4 } } },
        .{ .id = "review-2", .body = "Summary\nNext step", .target = .review },
        .{ .id = "file", .body = "File note", .target = .{ .file = .{ .path = "a.txt" } } },
        .{ .id = "review-1", .body = "Design question", .commentType = "CUSTOM", .target = .review },
    };
    const markdown = try serialize(std.testing.allocator, &comments, "Intro", "Outro", .{
        .repository_name = "rvw",
        .source_label = "PR #233",
    }, &.{"a.txt"}, &.{});
    defer std.testing.allocator.free(markdown);
    try std.testing.expectEqualStrings(
        "# Reviewing rvw: PR #233\n\nIntro\n\n## Review comments\n\n- Summary\n  Next step\n- [CUSTOM] Design question\n\n## File and line comments\n\n- a.txt - File note\n- a.txt:old:2-4 - Line note\n\nOutro\n",
        markdown,
    );
}

test "review-only Markdown has no location references or empty location section" {
    const comments = [_]model.Comment{
        .{ .id = "1", .body = "Summary", .target = .review },
        .{ .id = "2", .body = "Question", .commentType = "QUESTION", .target = .review },
    };
    const markdown = try serialize(std.testing.allocator, &comments, "", "", null, &.{}, &.{});
    defer std.testing.allocator.free(markdown);
    try std.testing.expectEqualStrings("## Review comments\n\n- Summary\n- [QUESTION] Question\n", markdown);
}

test "location comments get an H2 even without review comments" {
    const comments = [_]model.Comment{
        .{ .id = "1", .body = "Root note", .target = .{ .file = .{ .path = "README.md" } } },
    };
    const markdown = try serialize(std.testing.allocator, &comments, "", "", null, &.{}, &.{});
    defer std.testing.allocator.free(markdown);
    try std.testing.expectEqualStrings("## File and line comments\n\n- README.md - Root note\n", markdown);
}

test "a supplied review source must name both repository and source label" {
    const comments = [_]model.Comment{
        .{ .id = "1", .body = "Summary", .target = .review },
    };
    try std.testing.expectError(error.MissingReviewSource, serialize(std.testing.allocator, &comments, "", "", .{
        .repository_name = "",
        .source_label = "PR #100",
    }, &.{}, &.{}));
    try std.testing.expectError(error.MissingReviewSource, serialize(std.testing.allocator, &comments, "", "", .{
        .repository_name = "rvw",
        .source_label = "",
    }, &.{}, &.{}));
}

test "markdown export follows review creation order and file tree order" {
    const comments = [_]model.Comment{
        .{ .id = "line", .body = "Line note", .target = .{ .line = .{
            .path = "src/a-first.js",
            .side = .new,
            .startLine = 3,
            .endLine = 3,
        } } },
        .{ .id = "root", .body = "Root note", .target = .{ .file = .{ .path = "README.md" } } },
        .{ .id = "review-z", .body = "Z review", .target = .review },
        .{ .id = "review-a", .body = "A review", .target = .review },
    };
    const markdown = try serialize(
        std.testing.allocator,
        &comments,
        "",
        "",
        null,
        &.{ "src/a-first.js", "README.md" },
        &.{},
    );
    defer std.testing.allocator.free(markdown);
    try std.testing.expectEqualStrings(
        "## Review comments\n\n- Z review\n- A review\n\n## File and line comments\n\n- src/a-first.js:new:3 - Line note\n- README.md - Root note\n",
        markdown,
    );
}

test "type descriptions appear once before comments in supplied order" {
    const comments = [_]model.Comment{
        .{ .id = "question", .body = "Why?", .commentType = "QUESTION", .target = .review },
        .{ .id = "plain", .body = "Untyped", .target = .review },
        .{ .id = "issue-file", .body = "Fix this", .commentType = "ISSUE", .target = .{ .file = .{ .path = "a.txt" } } },
        .{ .id = "issue-review", .body = "Also fix this", .commentType = "ISSUE", .target = .review },
        .{ .id = "unlisted", .body = "Unlisted type", .commentType = "UNLISTED", .target = .review },
    };
    const descriptions = [_]comment_types.Description{
        .{ .name = "UNUSED", .description = "Never shown" },
        .{ .name = "ISSUE", .description = "Must fix" },
        .{ .name = "ISSUE", .description = "Duplicate entry" },
        .{ .name = "QUESTION", .description = "Needs clarification" },
        .{ .name = "BLANK", .description = "  " },
        .{ .name = "UNLISTED", .description = "" },
    };
    const markdown = try serialize(
        std.testing.allocator,
        &comments,
        "Intro",
        "",
        null,
        &.{"a.txt"},
        &descriptions,
    );
    defer std.testing.allocator.free(markdown);
    try std.testing.expectEqualStrings(
        "Intro\n\n## Comment Types\n\n- [ISSUE] - Must fix\n- [QUESTION] - Needs clarification\n\n## Review comments\n\n- [QUESTION] Why?\n- Untyped\n- [ISSUE] Also fix this\n- [UNLISTED] Unlisted type\n\n## File and line comments\n\n- a.txt - [ISSUE] Fix this\n",
        markdown,
    );
}

test "blank and escaped type descriptions follow comment type formatting" {
    const comments = [_]model.Comment{
        .{ .id = "blank", .body = "Blank", .commentType = "BLANK", .target = .review },
        .{ .id = "escaped", .body = "Escaped", .commentType = "A[B]\\C", .target = .review },
    };
    const descriptions = [_]comment_types.Description{
        .{ .name = "BLANK", .description = " \t\n " },
        .{ .name = "A[B]\\C", .description = "Safe" },
    };
    const markdown = try serialize(std.testing.allocator, &comments, "", "", null, &.{}, &descriptions);
    defer std.testing.allocator.free(markdown);
    try std.testing.expectEqualStrings(
        "## Comment Types\n\n- [A\\[B\\]\\\\C] - Safe\n\n## Review comments\n\n- [BLANK] Blank\n- [A\\[B\\]\\\\C] Escaped\n",
        markdown,
    );
}

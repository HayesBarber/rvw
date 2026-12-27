const std = @import("std");
const default_executables = @import("../../config/executables.zig").defaults;
const model = @import("../../app/model.zig");
const diff_provider = @import("interface.zig");
const repository = @import("../../util/repository.zig");
const snapshot_module = @import("git/snapshot.zig");
const metadata = @import("git/metadata.zig");
const file = @import("git/file.zig");
const file_content = @import("git/content.zig");
const patch = @import("git/patch.zig");

const Allocator = std.mem.Allocator;
const Io = std.Io;

pub const Comparison = snapshot_module.Comparison;
pub const reportTemporaryDiffLeftovers = patch.reportLeftovers;

pub const GitProvider = struct {
    arena: std.heap.ArenaAllocator,
    repository_root: []const u8,
    executable: []const u8,
    target_commit: ?[]const u8,
    overview: model.DiffOverview,
    file_contents: []model.FileContent,

    pub fn init(backing_allocator: Allocator, io: Io, path: []const u8, range: ?[]const u8, pr: ?u32, executable: []const u8) !GitProvider {
        return initComparison(backing_allocator, io, path, try snapshot_module.comparisonFromRange(range), pr, executable);
    }

    pub fn initComparison(backing_allocator: Allocator, io: Io, path: []const u8, comparison: Comparison, pr: ?u32, executable: []const u8) !GitProvider {
        const root = try repository.resolveRoot(io, backing_allocator, path, executable);
        defer backing_allocator.free(root);
        return initAtRoot(backing_allocator, io, root, comparison, pr, executable);
    }

    /// Uses the canonical root that the caller resolved or validated with Git.
    pub fn initAtRoot(backing_allocator: Allocator, io: Io, path: []const u8, comparison: Comparison, pr: ?u32, executable: []const u8) !GitProvider {
        var arena = std.heap.ArenaAllocator.init(backing_allocator);
        errdefer arena.deinit();
        const allocator = arena.allocator();

        const root = try allocator.dupe(u8, path);
        const snapshot = try snapshot_module.resolveComparison(allocator, io, root, comparison, executable);
        const changes = try metadata.enumerate(allocator, io, root, snapshot, executable);

        const diff_id = if (snapshot.head) |head|
            try std.fmt.allocPrint(allocator, "{s}..{s}", .{ snapshot.base, head })
        else
            try std.fmt.allocPrint(allocator, "working-tree:{s}", .{snapshot.base});

        const summaries = try metadata.summarize(allocator, changes);
        var file_contents: std.ArrayList(model.FileContent) = .empty;
        for (changes) |change| {
            try file_contents.append(allocator, try file.buildContent(allocator, io, root, snapshot, change, executable));
        }

        const source: model.DiffSource = if (pr) |number| .{ .pull_request = .{ .number = number } } else if (snapshot.head) |head|
            .{ .commit_range = .{ .base = snapshot.base, .head = head } }
        else
            .{ .working_tree = .{ .base = snapshot.base } };
        const label_source: model.DiffSource = if (pr == null and comparison == .working_tree and std.mem.eql(u8, comparison.working_tree.base, "HEAD"))
            .{ .working_tree = .{ .base = "HEAD" } }
        else
            source;
        const labels = try model.formatSourceLabels(allocator, label_source);
        const overview: model.DiffOverview = .{
            .id = diff_id,
            .repository = .{ .name = std.fs.path.basename(root) },
            .source = source,
            .sourceLabel = labels.full,
            .compactSourceLabel = labels.compact,
            .files = summaries,
        };

        const executable_copy = try allocator.dupe(u8, executable);
        const content_slice = try file_contents.toOwnedSlice(allocator);
        return .{
            .arena = arena,
            .repository_root = root,
            .executable = executable_copy,
            .target_commit = snapshot.head,
            .overview = overview,
            .file_contents = content_slice,
        };
    }

    pub fn deinit(self: *GitProvider) void {
        self.arena.deinit();
        self.* = undefined;
    }

    pub fn interface(self: *GitProvider) diff_provider.DiffProvider {
        return .{ .context = self, .vtable = &vtable };
    }

    fn getDiffOverview(context: *anyopaque, _: Io) !model.DiffOverview {
        const self: *GitProvider = @ptrCast(@alignCast(context));
        return self.overview;
    }

    fn getFileDiff(context: *anyopaque, io: Io, diff_id: []const u8, path: []const u8) !model.FileDiff {
        const self: *GitProvider = @ptrCast(@alignCast(context));
        if (!std.mem.eql(u8, diff_id, self.overview.id)) return error.UnknownDiff;
        for (self.overview.files, self.file_contents) |summary, *content| {
            if (std.mem.eql(u8, summary.path, path)) {
                try self.preparePatch(io, content);
                return .{
                    .path = summary.path,
                    .previousPath = summary.previousPath,
                    .status = summary.status,
                    .content = content.*,
                };
            }
        }
        return error.UnknownFile;
    }

    /// Prepare the patch on first display so opening a review does not run Git
    /// for every working-tree file. The viewer and search reuse these hunks.
    fn preparePatch(self: *GitProvider, io: Io, content: *model.FileContent) !void {
        if (content.* != .diff or content.diff.patchHunks != null) return;
        const old = content.diff.oldFile orelse return;
        const new = content.diff.newFile orelse {
            if (content.diff.deleted_lines.len == 0) {
                const count = file_content.lineCount(old.contents);
                if (count != 0) content.diff.deleted_lines = try self.arena.allocator().dupe(model.DeletedLineRange, &.{.{ .start = 1, .count = count }});
            }
            return;
        };
        const allocator = self.arena.allocator();
        if (std.mem.eql(u8, old.contents, new.contents)) {
            // A pure rename has no changed rows. The viewer needs a context
            // row to reveal a match in the unchanged text.
            if (new.contents.len != 0) content.diff.patchHunks = try patch.contextHunk(allocator, new.contents);
            return;
        }
        if (self.target_commit != null) return;

        const patch_text = try patch.fromCapturedText(self.arena.child_allocator, io, self.repository_root, self.executable, old.contents, new.contents);
        defer self.arena.child_allocator.free(patch_text);
        const hunks = try allocator.dupe(u8, patch_text);
        errdefer allocator.free(hunks);
        content.diff.deleted_lines = try patch.deletions(allocator, hunks);
        content.diff.patchHunks = hunks;
    }

    const vtable: diff_provider.DiffProvider.VTable = .{
        .getDiffOverview = getDiffOverview,
        .getFileDiff = getFileDiff,
    };
};

pub fn errorMessage(err: anyerror) []const u8 {
    return switch (err) {
        error.InvalidRange => "range must contain exactly two revisions separated by '..'",
        error.InvalidRevision => "range contains an unknown or non-commit revision",
        error.UnsupportedPath => "repository contains a changed path that is not valid UTF-8",
        error.GitOutputTooLarge => "Git change metadata exceeds the supported size",
        error.GitCommandFailed, error.MalformedGitOutput => "Git could not produce the diff snapshot",
        else => repository.errorMessage(err),
    };
}

test {
    _ = @import("git/snapshot.zig");
    _ = @import("git/metadata.zig");
    _ = @import("git/content.zig");
    _ = @import("git/patch.zig");
}

test "Git provider builds a deterministic working-tree review from a temporary repository" {
    const TestRepository = @import("../../testing/repository.zig").Repository;
    var fixture = try TestRepository.init(std.testing.allocator);
    defer fixture.deinit();

    try fixture.write("deleted.txt", "removed\n");
    try fixture.write("modified.txt", "before\n");
    try fixture.write("old.txt", "rename content\n");
    try fixture.write("binary.dat", "before\x00\n");
    try fixture.commit("initial snapshot");
    try fixture.git(&.{ "mv", "old.txt", "renamed.txt" });
    try fixture.write("binary.dat", "after\x00\n");
    try fixture.temporary.dir.deleteFile(std.testing.io, "deleted.txt");
    try fixture.write("modified.txt", "after\n");
    try fixture.write("untracked.txt", "one\ntwo\n");

    var provider = try GitProvider.init(
        std.testing.allocator,
        std.testing.io,
        fixture.root,
        null,
        null,
        default_executables.git,
    );
    defer provider.deinit();
    const diffs = provider.interface();
    const overview = try diffs.getDiffOverview(std.testing.io);

    try std.testing.expect(std.mem.startsWith(u8, overview.id, "working-tree:"));
    try std.testing.expectEqualStrings(std.fs.path.basename(fixture.root), overview.repository.name);
    try std.testing.expectEqualStrings("working tree", overview.sourceLabel);
    try std.testing.expectEqualStrings("working tree", overview.compactSourceLabel);
    try std.testing.expectEqual(@as(usize, 5), overview.files.len);
    try expectSummary(overview.files[0], "binary.dat", .modified, null, null);
    try expectSummary(overview.files[1], "deleted.txt", .deleted, 0, 1);
    try expectSummary(overview.files[2], "modified.txt", .modified, 1, 1);
    try expectSummary(overview.files[3], "renamed.txt", .renamed, 0, 0);
    try std.testing.expectEqualStrings("old.txt", overview.files[3].previousPath.?);
    try expectSummary(overview.files[4], "untracked.txt", .added, 2, 0);

    const binary = try diffs.getFileDiff(std.testing.io, overview.id, "binary.dat");
    try std.testing.expectEqual(model.UnavailableReason.binary, binary.content.unavailable.reason);

    const deleted = try diffs.getFileDiff(std.testing.io, overview.id, "deleted.txt");
    try std.testing.expectEqualStrings("removed\n", deleted.content.diff.oldFile.?.contents);
    try std.testing.expect(deleted.content.diff.newFile == null);
    try std.testing.expectEqualSlices(model.DeletedLineRange, &.{.{ .start = 1, .count = 1 }}, deleted.content.diff.deleted_lines);

    const modified = try diffs.getFileDiff(std.testing.io, overview.id, "modified.txt");
    try std.testing.expectEqualStrings("before\n", modified.content.diff.oldFile.?.contents);
    try std.testing.expectEqualStrings("after\n", modified.content.diff.newFile.?.contents);
    try std.testing.expect(std.mem.indexOf(u8, modified.content.diff.patchHunks.?, "\n-before\n+after\n") != null);

    const renamed = try diffs.getFileDiff(std.testing.io, overview.id, "renamed.txt");
    try std.testing.expectEqualStrings("@@ -1 +1 @@\n rename content\n", renamed.content.diff.patchHunks.?);
    try std.testing.expectEqual(@as(usize, 0), renamed.content.diff.deleted_lines.len);
    try std.testing.expectEqualStrings(renamed.content.diff.oldFile.?.contents, renamed.content.diff.newFile.?.contents);

    const untracked = try diffs.getFileDiff(std.testing.io, overview.id, "untracked.txt");
    try std.testing.expect(untracked.content.diff.oldFile == null);
    try std.testing.expectEqualStrings("one\ntwo\n", untracked.content.diff.newFile.?.contents);
    try std.testing.expect(untracked.content.diff.patchHunks == null);
    try std.testing.expectError(
        error.UnknownDiff,
        diffs.getFileDiff(std.testing.io, "stale-diff", "modified.txt"),
    );
    try std.testing.expectError(
        error.UnknownFile,
        diffs.getFileDiff(std.testing.io, overview.id, "missing.txt"),
    );
}

test "working-tree patch uses captured bytes and keeps repeated lines aligned" {
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var fixture = try @import("../../testing/repository.zig").Repository.init(allocator);
    defer fixture.deinit();
    try fixture.write("file.txt", "same\ncontext\nsame\ntail\n");
    try fixture.commit("base");
    try fixture.write("file.txt", "same\ncontext\nreplacement\ntail\n");

    var provider = try GitProvider.init(allocator, io, fixture.root, null, null, default_executables.git);
    defer provider.deinit();
    const diff_id = (try provider.interface().getDiffOverview(io)).id;
    try fixture.write("file.txt", "unrelated edit\n");
    const first = try provider.interface().getFileDiff(io, diff_id, "file.txt");
    const second = try provider.interface().getFileDiff(io, diff_id, "file.txt");
    const hunks = first.content.diff.patchHunks.?;
    try std.testing.expect(std.mem.indexOf(u8, hunks, "\n same\n context\n-same\n+replacement\n tail\n") != null);
    try std.testing.expectEqualSlices(model.DeletedLineRange, &.{.{ .start = 3, .count = 1 }}, first.content.diff.deleted_lines);
    try std.testing.expect(hunks.ptr == second.content.diff.patchHunks.?.ptr);
}

test "Git provider resolves explicit commit ranges independently of the working tree" {
    const TestRepository = @import("../../testing/repository.zig").Repository;
    var fixture = try TestRepository.init(std.testing.allocator);
    defer fixture.deinit();

    try fixture.write("renamed.txt", "base\n");
    try fixture.commit("base snapshot");
    const base = try fixture.revision("HEAD");
    defer std.testing.allocator.free(base);

    try fixture.git(&.{ "mv", "renamed.txt", "current.txt" });
    try fixture.write("current.txt", "base\nhead\n");
    try fixture.commit("head snapshot");
    const head = try fixture.revision("HEAD");
    defer std.testing.allocator.free(head);
    try fixture.write("current.txt", "uncommitted content must not leak\n");

    const range = try std.fmt.allocPrint(std.testing.allocator, "{s}..{s}", .{ base, head });
    defer std.testing.allocator.free(range);
    var provider = try GitProvider.init(
        std.testing.allocator,
        std.testing.io,
        fixture.root,
        range,
        null,
        default_executables.git,
    );
    defer provider.deinit();
    const diffs = provider.interface();
    const overview = try diffs.getDiffOverview(std.testing.io);

    try std.testing.expectEqualStrings(range, overview.id);
    try std.testing.expectEqualStrings(base, overview.source.commit_range.base);
    try std.testing.expectEqualStrings(head, overview.source.commit_range.head);
    try std.testing.expectEqualStrings(range, overview.sourceLabel);
    const compact_range = try std.fmt.allocPrint(std.testing.allocator, "{s}..{s}", .{ base[0..7], head[0..7] });
    defer std.testing.allocator.free(compact_range);
    try std.testing.expectEqualStrings(compact_range, overview.compactSourceLabel);
    try std.testing.expectEqual(@as(usize, 1), overview.files.len);
    try std.testing.expectEqual(model.FileStatus.renamed, overview.files[0].status);
    try std.testing.expectEqualStrings("renamed.txt", overview.files[0].previousPath.?);
    try std.testing.expectEqualStrings("current.txt", overview.files[0].path);

    const renamed = try diffs.getFileDiff(std.testing.io, overview.id, "current.txt");
    try std.testing.expectEqualStrings("renamed.txt", renamed.previousPath.?);
    try std.testing.expectEqualStrings("base\n", renamed.content.diff.oldFile.?.contents);
    try std.testing.expectEqualStrings("base\nhead\n", renamed.content.diff.newFile.?.contents);
}

test "commit patches identify removed lines in edited renames and deleted files" {
    const allocator = std.testing.allocator;
    var fixture = try @import("../../testing/repository.zig").Repository.init(allocator);
    defer fixture.deinit();

    const before = "before\tname.txt";
    const after = "after\nname.txt";
    const prefix = "first long unchanged line\nsecond long unchanged line\n";
    try fixture.write(before, prefix ++ "same\nkeep this marker\nsame\nlast long unchanged line\nold ending");
    try fixture.write("deleted.txt", "one\ntwo");
    try fixture.commit("base");
    try fixture.git(&.{ "mv", before, after });
    try fixture.write(after, prefix ++ "same\nkeep this marker\nlast long unchanged line\nnew ending");
    try fixture.temporary.dir.deleteFile(std.testing.io, "deleted.txt");
    try fixture.commit("target");

    var provider = try GitProvider.init(allocator, std.testing.io, fixture.root, "HEAD~1..HEAD", null, default_executables.git);
    defer provider.deinit();
    const overview = try provider.interface().getDiffOverview(std.testing.io);
    const rename = try provider.interface().getFileDiff(std.testing.io, overview.id, after);
    try std.testing.expectEqualStrings(before, rename.previousPath.?);
    try std.testing.expectEqualSlices(model.DeletedLineRange, &.{
        .{ .start = 5, .count = 1 },
        .{ .start = 7, .count = 1 },
    }, rename.content.diff.deleted_lines);
    try std.testing.expect(std.mem.indexOf(u8, rename.content.diff.patchHunks.?, "\n-same\n") != null);
    const deleted = try provider.interface().getFileDiff(std.testing.io, overview.id, "deleted.txt");
    try std.testing.expectEqualSlices(model.DeletedLineRange, &.{.{ .start = 1, .count = 2 }}, deleted.content.diff.deleted_lines);
}

fn expectSummary(
    summary: model.FileSummary,
    path: []const u8,
    status: model.FileStatus,
    additions: ?usize,
    deletions: ?usize,
) !void {
    try std.testing.expectEqualStrings(path, summary.path);
    try std.testing.expectEqual(status, summary.status);
    try std.testing.expectEqual(additions, summary.additions);
    try std.testing.expectEqual(deletions, summary.deletions);
}

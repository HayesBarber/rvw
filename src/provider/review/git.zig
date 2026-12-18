const std = @import("std");
const default_executables = @import("../../config/executables.zig").defaults;
const model = @import("../../app/model.zig");
const worktree = @import("../../util/repository.zig");
const diff = @import("../diff/git.zig");
const file = @import("../file/filesystem.zig");
const gitignore = @import("../filetree/gitignore.zig");
const walk = @import("../filetree/walk.zig");
const review = @import("interface.zig");
const CommitFiles = @import("commit_files.zig").CommitFiles;

const Allocator = std.mem.Allocator;
const Io = std.Io;

/// Retains the source arguments and atomically replaces all repository-backed
/// caches after a complete new snapshot has been constructed.
pub const GitReviewProvider = struct {
    arena: std.heap.ArenaAllocator,
    backing_allocator: Allocator,
    repository_path: []const u8,
    comparison: diff.Comparison,
    pr: ?u32,
    executable: []const u8,
    active: *Snapshot,

    const Snapshot = struct {
        git: diff.GitProvider,
        browsing: union(enum) {
            commit: CommitFiles,
            worktree: WorktreeFiles,
        },

        const WorktreeFiles = struct {
            all_files: walk.WalkFileTreeProvider,
            visible_files: gitignore.GitignoreFileTreeProvider,
            files: file.FilesystemFileProvider,
        };

        fn init(allocator: Allocator, io: Io, path: []const u8, comparison: diff.Comparison, pr: ?u32, executable: []const u8) !*Snapshot {
            const snapshot = try allocator.create(Snapshot);
            errdefer allocator.destroy(snapshot);

            snapshot.git = try diff.GitProvider.initAtRoot(allocator, io, path, comparison, pr, executable);
            errdefer snapshot.git.deinit();
            if (snapshot.git.target_commit) |target| {
                snapshot.browsing = .{ .commit = try CommitFiles.init(allocator, io, snapshot.git.repository_root, target, executable) };
                return snapshot;
            }

            snapshot.browsing = .{ .worktree = undefined };
            const local = &snapshot.browsing.worktree;
            local.all_files = try walk.WalkFileTreeProvider.init(allocator, io, path);
            errdefer local.all_files.deinit();
            local.visible_files = try gitignore.GitignoreFileTreeProvider.init(allocator, io, path, executable);
            errdefer local.visible_files.deinit();
            local.files = try file.FilesystemFileProvider.init(
                allocator,
                io,
                path,
                local.all_files.interface(),
            );
            return snapshot;
        }

        fn deinit(self: *Snapshot, allocator: Allocator) void {
            switch (self.browsing) {
                .commit => |*committed| committed.deinit(),
                .worktree => |*local| {
                    local.files.deinit();
                    local.visible_files.deinit();
                    local.all_files.deinit();
                },
            }
            self.git.deinit();
            allocator.destroy(self);
        }
    };

    pub fn init(backing_allocator: Allocator, io: Io, path: []const u8, range: ?[]const u8, pr: ?u32, executable: []const u8) !GitReviewProvider {
        const comparison = try @import("../diff/git/snapshot.zig").comparisonFromRange(range);
        return initComparison(backing_allocator, io, path, comparison, pr, executable);
    }

    pub fn initComparison(backing_allocator: Allocator, io: Io, path: []const u8, comparison: diff.Comparison, pr: ?u32, executable: []const u8) !GitReviewProvider {
        const root = try worktree.resolveRoot(io, backing_allocator, path, executable);
        defer backing_allocator.free(root);
        return initAtRoot(backing_allocator, io, root, comparison, pr, executable);
    }

    /// Uses the canonical root that the caller resolved or validated with Git.
    pub fn initAtRoot(backing_allocator: Allocator, io: Io, root: []const u8, comparison: diff.Comparison, pr: ?u32, executable: []const u8) !GitReviewProvider {
        var arena = std.heap.ArenaAllocator.init(backing_allocator);
        errdefer arena.deinit();
        const active = try Snapshot.init(backing_allocator, io, root, comparison, pr, executable);
        errdefer active.deinit(backing_allocator);
        const repository_path = try arena.allocator().dupe(u8, root);
        const storage = arena.allocator();
        const owned_comparison: diff.Comparison = switch (comparison) {
            .working_tree => |value| .{ .working_tree = .{ .base = try storage.dupe(u8, value.base) } },
            .commit_range => |value| .{ .commit_range = .{
                .base = try storage.dupe(u8, value.base),
                .head = try storage.dupe(u8, value.head),
            } },
        };
        const owned_executable = try arena.allocator().dupe(u8, executable);
        return .{
            .arena = arena,
            .backing_allocator = backing_allocator,
            .repository_path = repository_path,
            .comparison = owned_comparison,
            .pr = pr,
            .executable = owned_executable,
            .active = active,
        };
    }

    pub fn deinit(self: *GitReviewProvider) void {
        self.active.deinit(self.backing_allocator);
        self.arena.deinit();
        self.* = undefined;
    }

    pub fn interface(self: *GitReviewProvider) review.ReviewProvider {
        return .{ .context = self, .vtable = &vtable };
    }

    fn getDiffOverview(context: *anyopaque, io: Io) !model.DiffOverview {
        const self: *GitReviewProvider = @ptrCast(@alignCast(context));
        return self.active.git.interface().getDiffOverview(io);
    }

    fn getFileDiff(context: *anyopaque, io: Io, diff_id: []const u8, path: []const u8) !model.FileDiff {
        const self: *GitReviewProvider = @ptrCast(@alignCast(context));
        return self.active.git.interface().getFileDiff(io, diff_id, path);
    }

    fn getFiles(context: *anyopaque, io: Io) ![]const []const u8 {
        const self: *GitReviewProvider = @ptrCast(@alignCast(context));
        return switch (self.active.browsing) {
            .commit => |committed| committed.paths,
            .worktree => |*local| local.all_files.interface().getFiles(io),
        };
    }

    fn getFilesNotIgnored(context: *anyopaque, io: Io) ![]const []const u8 {
        const self: *GitReviewProvider = @ptrCast(@alignCast(context));
        return switch (self.active.browsing) {
            .commit => |committed| committed.paths,
            .worktree => |*local| local.visible_files.interface().getFiles(io),
        };
    }

    fn getFile(context: *anyopaque, io: Io, path: []const u8) !model.FileContent {
        const self: *GitReviewProvider = @ptrCast(@alignCast(context));
        return switch (self.active.browsing) {
            .commit => |*committed| committed.getFile(io, path),
            .worktree => |*local| local.files.interface().getFile(io, path),
        };
    }

    fn reload(context: *anyopaque, io: Io) !void {
        const self: *GitReviewProvider = @ptrCast(@alignCast(context));
        try worktree.validateRoot(io, self.backing_allocator, self.repository_path, self.executable);
        const replacement = try Snapshot.init(
            self.backing_allocator,
            io,
            self.repository_path,
            self.comparison,
            self.pr,
            self.executable,
        );
        const previous = self.active;
        self.active = replacement;
        previous.deinit(self.backing_allocator);
    }

    fn repositoryRoot(context: *anyopaque) []const u8 {
        const self: *GitReviewProvider = @ptrCast(@alignCast(context));
        return self.repository_path;
    }

    pub const CommitSnapshot = struct {
        target: []const u8,
        files: []const model.FileSummary,
        contents: []const model.FileContent,
    };

    /// The review provider owns the returned slices.
    /// A successful reload or provider destruction frees their data.
    pub fn commitSnapshot(self: *const GitReviewProvider) ?CommitSnapshot {
        const git = &self.active.git;
        return .{
            .target = git.target_commit orelse return null,
            .files = git.overview.files,
            .contents = git.file_contents,
        };
    }

    const vtable: review.ReviewProvider.VTable = .{
        .getDiffOverview = getDiffOverview,
        .getFileDiff = getFileDiff,
        .getFiles = getFiles,
        .getFilesNotIgnored = getFilesNotIgnored,
        .getFile = getFile,
        .reload = reload,
        .repositoryRoot = repositoryRoot,
    };
};

test "selected Git handles every review stage and remains selected on reload" {
    const Repository = @import("../../testing/repository.zig").Repository;
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var repository = try Repository.init(allocator);
    defer repository.deinit();
    try repository.write(".gitignore", "ignored.txt\n");
    try repository.write("file.txt", "base\n");
    try repository.commit("base");
    try repository.write("file.txt", "head\n");
    try repository.commit("head");
    try repository.write("file.txt", "working\n");
    try repository.write("ignored.txt", "ignored\n");
    try repository.write("untracked.txt", "untracked\n");
    const executable = try repository.writeExecutable(".git/tools with spaces/custom git",
        \\#!/bin/sh
        \\printf '%s\n' "$*" >> "$0.calls"
        \\exec git "$@"
        \\
    );
    defer allocator.free(executable);
    var provider = try GitReviewProvider.init(allocator, io, repository.root, null, null, executable);
    defer provider.deinit();
    const reviews = provider.interface();
    const overview = try reviews.getDiffOverview(io);
    const initial = try reviews.getFileDiff(io, overview.id, "file.txt");
    try std.testing.expectEqualStrings("head\n", initial.content.diff.oldFile.?.contents);
    try std.testing.expectEqualStrings("working\n", initial.content.diff.newFile.?.contents);
    const files = try reviews.getFilesNotIgnored(io);
    for (files) |path| try std.testing.expect(!std.mem.eql(u8, path, "ignored.txt"));
    const calls = try repository.temporary.dir.readFileAlloc(io, ".git/tools with spaces/custom git.calls", allocator, .unlimited);
    defer allocator.free(calls);
    // Root discovery, HEAD, metadata, untracked files, old contents, patch, visible files.
    try std.testing.expectEqual(@as(usize, 7), std.mem.count(u8, calls, "\n"));
    for ([_][]const u8{ "--show-toplevel", "HEAD^{commit}", " diff ", "ls-files --others", " show ", "--no-index", "ls-files --cached" }) |command| {
        try std.testing.expect(std.mem.indexOf(u8, calls, command) != null);
    }
    try repository.write("file.txt", "reloaded\n");
    try reviews.reload(io);
    const refreshed = try reviews.getDiffOverview(io);
    const reloaded = try reviews.getFileDiff(io, refreshed.id, "file.txt");
    try std.testing.expectEqualStrings("reloaded\n", reloaded.content.diff.newFile.?.contents);
    try repository.temporary.dir.deleteFile(io, ".git/tools with spaces/custom git");
    try std.testing.expectError(error.GitNotFound, reviews.reload(io));
    const retained = try reviews.getFileDiff(io, refreshed.id, "file.txt");
    try std.testing.expectEqualStrings("reloaded\n", retained.content.diff.newFile.?.contents);

    const replacement = try repository.writeExecutable(".git/tools with spaces/custom git",
        \\#!/bin/sh
        \\printf '%s\n' "$*" >> "$0.range-calls"
        \\exec git "$@"
        \\
    );
    defer allocator.free(replacement);
    var ranged = try GitReviewProvider.init(allocator, io, repository.root, "HEAD~1..HEAD", null, executable);
    defer ranged.deinit();
    const ranged_overview = try ranged.interface().getDiffOverview(io);
    const committed = try ranged.interface().getFileDiff(io, ranged_overview.id, "file.txt");
    try std.testing.expectEqualStrings("base\n", committed.content.diff.oldFile.?.contents);
    try std.testing.expectEqualStrings("head\n", committed.content.diff.newFile.?.contents);
    const range_calls = try repository.temporary.dir.readFileAlloc(io, ".git/tools with spaces/custom git.range-calls", allocator, .unlimited);
    defer allocator.free(range_calls);
    // Root discovery, both revisions, diff metadata, contents, patch, and target tree.
    try std.testing.expectEqual(@as(usize, 8), std.mem.count(u8, range_calls, "\n"));
    try std.testing.expect(std.mem.indexOf(u8, range_calls, " ls-tree ") != null);
    const ordinary = try ranged.interface().getFile(io, "file.txt");
    try std.testing.expectEqualStrings("head\n", ordinary.file.file.contents);
}

test "range browsing pins target paths and file contents until reload" {
    const Repository = @import("../../testing/repository.zig").Repository;
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var repository = try Repository.init(allocator);
    defer repository.deinit();
    try repository.write(".gitignore", "ignored.txt\n");
    try repository.write("stable.txt", "committed\n");
    try repository.write("deleted.txt", "base side\n");
    try repository.commit("base");
    try repository.git(&.{ "branch", "review-base" });
    try repository.temporary.dir.deleteFile(io, "deleted.txt");
    const special_path = "nested/a space\tand\nnewline.txt";
    try repository.write(special_path, "target only\n");
    try repository.write("binary.txt", "binary\x00data");
    try repository.write("encoding.txt", "\xff");
    try repository.temporary.dir.symLink(io, "stable.txt", "link.txt", .{});
    try repository.commit("target");
    try repository.git(&.{ "branch", "review-target" });
    try repository.write("next.txt", "next target\n");
    try repository.commit("next");
    try repository.git(&.{ "branch", "review-next" });
    try repository.git(&.{ "checkout", "--quiet", "--detach", "review-base" });
    try repository.write("local-only.txt", "local tracked\n");
    try repository.commit("local");
    try repository.write("stable.txt", "local edit\n");
    try repository.write("untracked.txt", "local untracked\n");
    try repository.write("ignored.txt", "local ignored\n");
    const executable = try repository.writeExecutable(".git/custom git",
        \\#!/bin/sh
        \\case "$*" in
        \\  *' ls-tree '*) [ ! -f "$0.fail" ] || exit 7;;
        \\esac
        \\exec git "$@"
        \\
    );
    defer allocator.free(executable);
    var provider = try GitReviewProvider.init(allocator, io, repository.root, "review-base..review-target", null, executable);
    defer provider.deinit();
    const reviews = provider.interface();
    const all = try reviews.getFiles(io);
    const visible = try reviews.getFilesNotIgnored(io);
    try std.testing.expectEqual(all.ptr, visible.ptr);
    try std.testing.expectEqual(@as(usize, 6), all.len);
    for ([_][]const u8{ ".gitignore", "stable.txt", special_path, "binary.txt", "encoding.txt", "link.txt" }) |expected| {
        const found = for (all) |path| {
            if (std.mem.eql(u8, path, expected)) break true;
        } else false;
        try std.testing.expect(found);
    }
    for ([_][]const u8{ "deleted.txt", "local-only.txt", "untracked.txt", "ignored.txt" }) |absent| {
        try std.testing.expectError(error.UnknownFile, reviews.getFile(io, absent));
    }
    try std.testing.expectEqualStrings("committed\n", (try reviews.getFile(io, "stable.txt")).file.file.contents);
    try std.testing.expectEqualStrings("target only\n", (try reviews.getFile(io, special_path)).file.file.contents);
    try std.testing.expectEqual(.binary, (try reviews.getFile(io, "binary.txt")).unavailable.reason);
    try std.testing.expectEqual(.invalid_utf8, (try reviews.getFile(io, "encoding.txt")).unavailable.reason);
    try std.testing.expectEqual(.symlink, (try reviews.getFile(io, "link.txt")).unavailable.reason);

    const original = try reviews.getDiffOverview(io);
    const deletion = try reviews.getFileDiff(io, original.id, "deleted.txt");
    try std.testing.expectEqualStrings("base side\n", deletion.content.diff.oldFile.?.contents);
    try repository.git(&.{ "branch", "-f", "review-target", "review-next" });
    try std.testing.expectError(error.UnknownFile, reviews.getFile(io, "next.txt"));
    try repository.write(".git/custom git.fail", "");
    try std.testing.expectError(error.GitCommandFailed, reviews.reload(io));
    try std.testing.expectEqualStrings(original.id, (try reviews.getDiffOverview(io)).id);
    try std.testing.expectEqualStrings("committed\n", (try reviews.getFile(io, "stable.txt")).file.file.contents);
    try repository.temporary.dir.deleteFile(io, ".git/custom git.fail");
    try reviews.reload(io);
    try std.testing.expectEqualStrings("next target\n", (try reviews.getFile(io, "next.txt")).file.file.contents);
    try std.testing.expectEqual(@as(usize, 7), (try reviews.getFiles(io)).len);
}

test "selected Git failures at each review stage do not use another executable" {
    const Repository = @import("../../testing/repository.zig").Repository;
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var repository = try Repository.init(allocator);
    defer repository.deinit();
    try repository.write("file.txt", "before\n");
    try repository.commit("base");
    try repository.write("file.txt", "after\n");
    for ([_]struct { pattern: []const u8, expected: anyerror }{
        .{ .pattern = "*--show-toplevel*", .expected = error.NotGitRepository },
        .{ .pattern = "*HEAD*", .expected = error.InvalidRevision },
        .{ .pattern = "*' diff '*", .expected = error.GitCommandFailed },
        .{ .pattern = "*'ls-files --others'*", .expected = error.GitCommandFailed },
        .{ .pattern = "*' show '*", .expected = error.GitCommandFailed },
        .{ .pattern = "*'ls-files --cached'*", .expected = error.GitCommandFailed },
    }) |case| {
        const script = try std.fmt.allocPrint(allocator, "#!/bin/sh\ncase \"$*\" in {s}) exit 7;; esac\nexec git \"$@\"\n", .{case.pattern});
        defer allocator.free(script);
        const executable = try repository.writeExecutable(".git/failing git", script);
        defer allocator.free(executable);
        try std.testing.expectError(case.expected, GitReviewProvider.init(allocator, io, repository.root, null, null, executable));
    }
    try std.testing.expectError(error.GitNotFound, GitReviewProvider.init(allocator, io, repository.root, null, null, "/rvw-missing-git"));
    try repository.write(".git/not executable", "not executable\n");
    const not_executable = try std.fs.path.join(allocator, &.{ repository.root, ".git/not executable" });
    defer allocator.free(not_executable);
    try std.testing.expectError(error.AccessDenied, GitReviewProvider.init(allocator, io, repository.root, null, null, not_executable));
}

test "reload swaps in new working-tree contents" {
    const TestRepository = @import("../../testing/repository.zig").Repository;
    var repository = try TestRepository.init(std.testing.allocator);
    defer repository.deinit();

    try repository.write("changed.txt", "original\n");
    try repository.commit("initial");
    try repository.write("changed.txt", "first\n");

    var provider = try GitReviewProvider.init(
        std.testing.allocator,
        std.testing.io,
        repository.root,
        null,
        null,
        default_executables.git,
    );
    defer provider.deinit();
    const reviews = provider.interface();
    const initial = try reviews.getDiffOverview(std.testing.io);
    const first = try reviews.getFileDiff(std.testing.io, initial.id, "changed.txt");
    try std.testing.expectEqualStrings("first\n", first.content.diff.newFile.?.contents);

    try repository.write("changed.txt", "second\n");
    try reviews.reload(std.testing.io);
    const refreshed = try reviews.getDiffOverview(std.testing.io);
    const second = try reviews.getFileDiff(std.testing.io, refreshed.id, "changed.txt");
    try std.testing.expectEqualStrings("second\n", second.content.diff.newFile.?.contents);
}

test "reload rejects a parent worktree and keeps the prior snapshot" {
    const TestRepository = @import("../../testing/repository.zig").Repository;
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var parent = try TestRepository.init(allocator);
    defer parent.deinit();
    try parent.write("parent.txt", "parent\n");
    try parent.commit("parent");
    try parent.write("nested/changed.txt", "original\n");
    try parent.git(&.{ "-C", "nested", "init", "--quiet" });
    try parent.git(&.{ "-C", "nested", "add", "changed.txt" });
    try parent.git(&.{ "-C", "nested", "-c", "user.name=test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgSign=false", "commit", "--quiet", "-m", "initial" });
    try parent.write("nested/changed.txt", "changed\n");
    try parent.write("nested/subdirectory/file.txt", "inside\n");
    const input = try std.fs.path.join(allocator, &.{ parent.root, "nested/subdirectory" });
    defer allocator.free(input);
    const root = try std.fs.path.join(allocator, &.{ parent.root, "nested" });
    defer allocator.free(root);

    var provider = try GitReviewProvider.init(
        allocator,
        io,
        input,
        null,
        null,
        default_executables.git,
    );
    defer provider.deinit();
    const reviews = provider.interface();
    try std.testing.expectEqualStrings(root, reviews.repositoryRoot());
    for ([_][]const []const u8{ try reviews.getFiles(io), try reviews.getFilesNotIgnored(io) }) |paths| {
        for (paths) |path| {
            if (std.mem.eql(u8, path, "changed.txt")) break;
        } else return error.TestExpectedEqual;
    }
    try std.testing.expectEqualStrings("changed\n", (try reviews.getFile(io, "changed.txt")).file.file.contents);
    const overview = try reviews.getDiffOverview(io);
    const change = try reviews.getFileDiff(io, overview.id, "changed.txt");
    try std.testing.expectEqualStrings("original\n", change.content.diff.oldFile.?.contents);

    try parent.temporary.dir.deleteTree(io, "nested/.git");
    try std.testing.expectError(error.NotRepositoryRoot, reviews.reload(io));
    try std.testing.expectEqualStrings(root, reviews.repositoryRoot());
    const retained = try reviews.getFileDiff(io, overview.id, "changed.txt");
    try std.testing.expectEqualStrings("changed\n", retained.content.diff.newFile.?.contents);
}

test "reload re-resolves symbolic ranges while explicit commit ranges stay fixed" {
    const TestRepository = @import("../../testing/repository.zig").Repository;
    var repository = try TestRepository.init(std.testing.allocator);
    defer repository.deinit();

    try repository.write("file.txt", "one\n");
    try repository.commit("one");
    const first_commit = try repository.revision("HEAD");
    defer std.testing.allocator.free(first_commit);
    try repository.write("file.txt", "two\n");
    try repository.commit("two");
    const second_commit = try repository.revision("HEAD");
    defer std.testing.allocator.free(second_commit);

    var symbolic = try GitReviewProvider.init(
        std.testing.allocator,
        std.testing.io,
        repository.root,
        "HEAD~1..HEAD",
        null,
        default_executables.git,
    );
    defer symbolic.deinit();
    const explicit_range = try std.fmt.allocPrint(
        std.testing.allocator,
        "{s}..{s}",
        .{ first_commit, second_commit },
    );
    defer std.testing.allocator.free(explicit_range);
    var explicit = try GitReviewProvider.init(
        std.testing.allocator,
        std.testing.io,
        repository.root,
        explicit_range,
        null,
        default_executables.git,
    );
    defer explicit.deinit();
    const explicit_overview = try explicit.interface().getDiffOverview(std.testing.io);
    const explicit_id = try std.testing.allocator.dupe(u8, explicit_overview.id);
    defer std.testing.allocator.free(explicit_id);

    try repository.write("file.txt", "three\n");
    try repository.commit("three");
    const third_commit = try repository.revision("HEAD");
    defer std.testing.allocator.free(third_commit);
    try symbolic.interface().reload(std.testing.io);
    try explicit.interface().reload(std.testing.io);

    const symbolic_source = (try symbolic.interface().getDiffOverview(std.testing.io)).source.commit_range;
    try std.testing.expectEqualStrings(second_commit, symbolic_source.base);
    try std.testing.expectEqualStrings(third_commit, symbolic_source.head);
    try std.testing.expectEqualStrings(
        explicit_id,
        (try explicit.interface().getDiffOverview(std.testing.io)).id,
    );
}

test "PR source survives snapshot reload and serializes for transports" {
    const Repository = @import("../../testing/repository.zig").Repository;
    var repository = try Repository.init(std.testing.allocator);
    defer repository.deinit();
    try repository.write("file.txt", "base\n");
    try repository.commit("base");
    try repository.write("file.txt", "head\n");
    try repository.commit("head");
    var provider = try GitReviewProvider.init(std.testing.allocator, std.testing.io, repository.root, "HEAD~1..HEAD", 100, default_executables.git);
    defer provider.deinit();
    for (0..2) |_| {
        const overview = try provider.interface().getDiffOverview(std.testing.io);
        try std.testing.expectEqual(@as(u32, 100), overview.source.pull_request.number);
        try std.testing.expectEqualStrings("PR #100", overview.sourceLabel);
        try std.testing.expectEqualStrings("PR #100", overview.compactSourceLabel);
        try std.testing.expectEqual(@as(usize, 1), overview.files.len);
        const json = try std.json.Stringify.valueAlloc(std.testing.allocator, overview.source, .{});
        defer std.testing.allocator.free(json);
        const parsed = try std.json.parseFromSlice(struct { kind: []const u8, number: u32 }, std.testing.allocator, json, .{});
        defer parsed.deinit();
        try std.testing.expectEqualStrings("pull-request", parsed.value.kind);
        try std.testing.expectEqual(@as(u32, 100), parsed.value.number);
        try provider.interface().reload(std.testing.io);
    }
}

test "explicit working-tree base includes committed staged unstaged and untracked changes without modifying the repository" {
    const Repository = @import("../../testing/repository.zig").Repository;
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var repository = try Repository.init(allocator);
    defer repository.deinit();
    try repository.write(".gitignore", "ignored.txt\n");
    try repository.write("committed.txt", "base\n");
    try repository.write("staged.txt", "base\n");
    try repository.write("mixed.txt", "base\n");
    try repository.write("deleted.txt", "removed\n");
    try repository.write("old.txt", "rename content\n");
    try repository.write("binary.dat", "base\x00\n");
    try repository.commit("base");
    const base = try repository.revision("HEAD");
    defer allocator.free(base);
    try repository.write("committed.txt", "head\n");
    try repository.commit("head");
    try repository.write("staged.txt", "staged\n");
    try repository.write("mixed.txt", "index\n");
    try repository.git(&.{ "add", "staged.txt", "mixed.txt" });
    try repository.write("mixed.txt", "working\n");
    try repository.git(&.{ "mv", "old.txt", "renamed.txt" });
    try repository.temporary.dir.deleteFile(io, "deleted.txt");
    try repository.write("binary.dat", "working\x00\n");
    try repository.write("untracked.txt", "untracked\n");
    try repository.write("ignored.txt", "ignored\n");

    const paths = [_][]const u8{ ".git/HEAD", "committed.txt", "staged.txt", "mixed.txt", "renamed.txt", "binary.dat", "untracked.txt", "ignored.txt" };
    var contents_before: [paths.len][]u8 = undefined;
    for (paths, &contents_before) |path, *contents| {
        contents.* = try repository.temporary.dir.readFileAlloc(io, path, allocator, .unlimited);
    }
    defer for (contents_before) |contents| allocator.free(contents);

    // Compare exact repository state before and after creation and reload.
    const process = @import("../../util/git_process.zig");
    const before = try process.run(allocator, io, &.{ "git", "--no-optional-locks", "-C", repository.root, "status", "--porcelain=v1", "--branch", "--untracked-files=all" }, process.maximum_metadata_size);
    defer allocator.free(before);
    const index_before = try repository.temporary.dir.readFileAlloc(io, ".git/index", allocator, .unlimited);
    defer allocator.free(index_before);
    const executable = try repository.writeExecutable(".git/selected git",
        \\#!/bin/sh
        \\printf '%s\n' "$*" >> "$0.calls"
        \\exec git "$@"
        \\
    );
    defer allocator.free(executable);
    var provider = try GitReviewProvider.initComparison(allocator, io, repository.root, .{ .working_tree = .{ .base = base } }, null, executable);
    defer provider.deinit();
    const reviews = provider.interface();
    for (0..2) |_| {
        const overview = try reviews.getDiffOverview(io);
        try std.testing.expectEqualStrings(base, overview.source.working_tree.base);
        const label = try std.fmt.allocPrint(allocator, "{s}..working tree", .{base});
        defer allocator.free(label);
        try std.testing.expectEqualStrings(label, overview.sourceLabel);
        const compact = try std.fmt.allocPrint(allocator, "{s}..working tree", .{base[0..7]});
        defer allocator.free(compact);
        try std.testing.expectEqualStrings(compact, overview.compactSourceLabel);
        try std.testing.expectEqual(@as(usize, 7), overview.files.len);
        for ([_]struct { path: []const u8, expected: []const u8 }{
            .{ .path = "committed.txt", .expected = "head\n" },
            .{ .path = "staged.txt", .expected = "staged\n" },
            .{ .path = "mixed.txt", .expected = "working\n" },
        }) |case| {
            const changed = try reviews.getFileDiff(io, overview.id, case.path);
            try std.testing.expectEqualStrings("base\n", changed.content.diff.oldFile.?.contents);
            try std.testing.expectEqualStrings(case.expected, changed.content.diff.newFile.?.contents);
        }
        const deleted = try reviews.getFileDiff(io, overview.id, "deleted.txt");
        try std.testing.expectEqual(model.FileStatus.deleted, deleted.status);
        try std.testing.expectEqualStrings("removed\n", deleted.content.diff.oldFile.?.contents);
        try std.testing.expect(deleted.content.diff.newFile == null);
        const renamed = try reviews.getFileDiff(io, overview.id, "renamed.txt");
        try std.testing.expectEqual(model.FileStatus.renamed, renamed.status);
        try std.testing.expectEqualStrings("old.txt", renamed.previousPath.?);
        try std.testing.expectEqualStrings("rename content\n", renamed.content.diff.oldFile.?.contents);
        try std.testing.expectEqualStrings("rename content\n", renamed.content.diff.newFile.?.contents);
        const untracked = try reviews.getFileDiff(io, overview.id, "untracked.txt");
        try std.testing.expect(untracked.content.diff.oldFile == null);
        try std.testing.expectEqualStrings("untracked\n", untracked.content.diff.newFile.?.contents);
        const binary = try reviews.getFileDiff(io, overview.id, "binary.dat");
        try std.testing.expectEqual(model.UnavailableReason.binary, binary.content.unavailable.reason);
        try std.testing.expectError(error.UnknownFile, reviews.getFileDiff(io, overview.id, "ignored.txt"));
        try reviews.reload(io);
    }
    const after = try process.run(allocator, io, &.{ "git", "--no-optional-locks", "-C", repository.root, "status", "--porcelain=v1", "--branch", "--untracked-files=all" }, process.maximum_metadata_size);
    defer allocator.free(after);
    try std.testing.expectEqualStrings(before, after);
    const index_after = try repository.temporary.dir.readFileAlloc(io, ".git/index", allocator, .unlimited);
    defer allocator.free(index_after);
    try std.testing.expectEqualSlices(u8, index_before, index_after);
    for (paths, contents_before) |path, contents| {
        const current = try repository.temporary.dir.readFileAlloc(io, path, allocator, .unlimited);
        defer allocator.free(current);
        try std.testing.expectEqualSlices(u8, contents, current);
    }
    const calls = try repository.temporary.dir.readFileAlloc(io, ".git/selected git.calls", allocator, .unlimited);
    defer allocator.free(calls);
    try std.testing.expect(std.mem.indexOf(u8, calls, base) != null);
    try std.testing.expect(std.mem.indexOf(u8, calls, "HEAD") == null);
    try repository.temporary.dir.deleteFile(io, ".git/selected git");
    try std.testing.expectError(error.GitNotFound, reviews.reload(io));
    try std.testing.expectEqualStrings(base, (try reviews.getDiffOverview(io)).source.working_tree.base);
}

test "clean working tree can be compared against an older commit" {
    const Repository = @import("../../testing/repository.zig").Repository;
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var repository = try Repository.init(allocator);
    defer repository.deinit();
    try repository.write("file.txt", "base\n");
    try repository.commit("base");
    const base = try repository.revision("HEAD");
    defer allocator.free(base);
    try repository.write("file.txt", "head\n");
    try repository.commit("head");
    var provider = try GitReviewProvider.initComparison(allocator, io, repository.root, .{ .working_tree = .{ .base = base } }, null, default_executables.git);
    defer provider.deinit();
    const overview = try provider.interface().getDiffOverview(io);
    try std.testing.expectEqual(@as(usize, 1), overview.files.len);
    const changed = try provider.interface().getFileDiff(io, overview.id, "file.txt");
    try std.testing.expectEqualStrings("base\n", changed.content.diff.oldFile.?.contents);
    try std.testing.expectEqualStrings("head\n", changed.content.diff.newFile.?.contents);
    try std.testing.expectError(error.InvalidRevision, GitReviewProvider.initComparison(allocator, io, repository.root, .{ .working_tree = .{ .base = "missing-commit" } }, null, default_executables.git));
}

test "explicit commit endpoints compare file states directly across divergent history" {
    const Repository = @import("../../testing/repository.zig").Repository;
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var repository = try Repository.init(allocator);
    defer repository.deinit();
    try repository.write("file.txt", "ancestor\n");
    try repository.commit("ancestor");
    try repository.write("file.txt", "base\n");
    try repository.commit("base");
    const base = try repository.revision("HEAD");
    defer allocator.free(base);
    try repository.git(&.{ "checkout", "--quiet", "--detach", "HEAD~1" });
    try repository.write("file.txt", "target\n");
    try repository.commit("target");
    const head = try repository.revision("HEAD");
    defer allocator.free(head);
    try repository.write("file.txt", "working\n");
    var provider = try GitReviewProvider.initComparison(allocator, io, repository.root, .{ .commit_range = .{ .base = base, .head = head } }, null, default_executables.git);
    defer provider.deinit();
    for (0..2) |_| {
        const overview = try provider.interface().getDiffOverview(io);
        try std.testing.expectEqualStrings(base, overview.source.commit_range.base);
        try std.testing.expectEqualStrings(head, overview.source.commit_range.head);
        const changed = try provider.interface().getFileDiff(io, overview.id, "file.txt");
        try std.testing.expectEqualStrings("base\n", changed.content.diff.oldFile.?.contents);
        try std.testing.expectEqualStrings("target\n", changed.content.diff.newFile.?.contents);
        try provider.interface().reload(io);
    }
    try std.testing.expectError(error.InvalidRevision, GitReviewProvider.initComparison(allocator, io, repository.root, .{ .commit_range = .{ .base = base, .head = "missing-commit" } }, null, default_executables.git));
}

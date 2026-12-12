const std = @import("std");
const git = @import("git_process.zig");

/// Finds the worktree that contains path. The caller owns the canonical result.
pub fn resolveRoot(io: std.Io, allocator: std.mem.Allocator, path: []const u8, executable: []const u8) ![:0]u8 {
    const metadata = std.Io.Dir.cwd().statFile(io, path, .{}) catch |err| switch (err) {
        error.FileNotFound => return error.RepositoryPathMissing,
        else => |unexpected| return unexpected,
    };
    if (metadata.kind != .directory) return error.NotDirectory;
    const canonical = try std.Io.Dir.cwd().realPathFileAlloc(io, path, allocator);
    defer allocator.free(canonical);

    const result = try git.runResult(
        allocator,
        io,
        &.{ executable, "-C", canonical, "rev-parse", "--show-toplevel" },
        git.maximum_revision_size,
    );
    defer allocator.free(result.stdout);
    if (!git.exitedSuccessfully(result.term)) return error.NotGitRepository;
    const reported_root = if (std.mem.endsWith(u8, result.stdout, "\n"))
        result.stdout[0 .. result.stdout.len - 1]
    else
        result.stdout;
    if (!std.fs.path.isAbsolute(reported_root) or std.mem.indexOfScalar(u8, reported_root, 0) != null) return error.NotGitRepository;
    return std.Io.Dir.cwd().realPathFileAlloc(io, reported_root, allocator);
}

/// Checks that Git still reports the root saved when the review opened.
pub fn validateRoot(io: std.Io, allocator: std.mem.Allocator, root: []const u8, executable: []const u8) !void {
    const resolved = try resolveRoot(io, allocator, root, executable);
    defer allocator.free(resolved);
    if (!std.mem.eql(u8, root, resolved)) return error.NotRepositoryRoot;
}

pub fn errorMessage(err: anyerror) []const u8 {
    return switch (err) {
        error.RepositoryPathMissing => "repository path does not exist",
        error.NotDirectory => "repository path is not a directory",
        error.NotGitRepository => "path is outside a Git worktree",
        error.NotRepositoryRoot => "the saved path is no longer the Git worktree root",
        error.GitNotFound, error.AccessDenied, error.InvalidExe => git.unavailable_message,
        else => @errorName(err),
    };
}

test "resolve worktree roots through nested and symbolic paths" {
    const Repository = @import("../testing/repository.zig").Repository;
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var fixture = try Repository.init(allocator);
    defer fixture.deinit();
    try fixture.write("nested/file.txt", "base\n");
    try fixture.commit("initial");
    try fixture.git(&.{ "worktree", "add", "--quiet", "--detach", "linked ", "HEAD" });
    try fixture.temporary.dir.symLink(io, "linked /nested", "alias", .{ .is_directory = true });
    const linked = try std.fs.path.join(allocator, &.{ fixture.root, "linked " });
    defer allocator.free(linked);

    for ([_]struct { input: []const u8, expected: []const u8 }{
        .{ .input = ".", .expected = fixture.root },
        .{ .input = "nested", .expected = fixture.root },
        .{ .input = "linked /nested", .expected = linked },
        .{ .input = "alias", .expected = linked },
    }) |case| {
        const path = try std.fs.path.join(allocator, &.{ fixture.root, case.input });
        defer allocator.free(path);
        const root = try resolveRoot(io, allocator, path, "git");
        defer allocator.free(root);
        try std.testing.expectEqualStrings(case.expected, root);
    }
}

test "invalid worktree inputs have distinct errors" {
    const Repository = @import("../testing/repository.zig").Repository;
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var fixture = try Repository.init(allocator);
    defer fixture.deinit();
    try fixture.write("file.txt", "file\n");

    for ([_]struct { input: []const u8, expected: anyerror }{
        .{ .input = "missing", .expected = error.RepositoryPathMissing },
        .{ .input = "file.txt", .expected = error.NotDirectory },
        .{ .input = ".git", .expected = error.NotGitRepository },
    }) |case| {
        const path = try std.fs.path.join(allocator, &.{ fixture.root, case.input });
        defer allocator.free(path);
        try std.testing.expectError(case.expected, resolveRoot(io, allocator, path, "git"));
    }
    try std.testing.expectError(error.GitNotFound, resolveRoot(io, allocator, fixture.root, "/rvw-missing-git"));
}

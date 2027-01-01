const std = @import("std");
const zli = @import("zli");
const config = @import("../config/config.zig");
const default_executables = @import("../config/executables.zig").defaults;
const log = @import("../log/log.zig");
const last_commit = @import("../util/last_commit.zig");
const pull_request = @import("../util/pull_request.zig");
const worktree = @import("../util/repository.zig");

pub const Source = union(enum) {
    worktree,
    interactive,
    range: []const u8,
    last_commit,
    pr: u32,
};

const Request = struct {
    directory: []const u8 = ".",
    log_level: ?[]const u8 = null,
    source: Source = .worktree,
};

pub fn openReview(ctx: zli.CommandContext, source: Source) !void {
    const directory = ctx.flag("directory", []const u8);
    if (directory.len == 0) {
        std.log.err("the directory cannot be empty", .{});
        return error.InvalidUsage;
    }

    const log_level = if (ctx.isFlagSet("log-level")) ctx.flag("log-level", []const u8) else null;
    if (log_level) |value| {
        if (log.Level.parse(value) == null) {
            std.log.err("{s}", .{log.invalid_level_message});
            return error.InvalidUsage;
        }
    }

    const home = if (ctx.environ_map) |environ| environ.get("HOME") else null;
    try run(ctx.io, ctx.allocator, home, ctx.writer, .{
        .directory = directory,
        .log_level = log_level,
        .source = source,
    });
}

fn run(io: std.Io, allocator: std.mem.Allocator, home: ?[]const u8, writer: *std.Io.Writer, request: Request) !void {
    var configuration = config.load(allocator, io, .{ .home = home }) catch |err| {
        std.log.err("unable to load user configuration: {t}", .{err});
        return error.LaunchFailed;
    };
    defer configuration.deinit();
    if (configuration.snapshot.diagnostic) |diagnostic| {
        std.log.warn("{s}: {s}", .{ diagnostic.path, diagnostic.message });
    }
    const executables = config.Executables.fromSnapshot(configuration.snapshot);

    const directory = worktree.resolveRoot(io, allocator, request.directory, executables.git) catch |err| {
        std.log.err("{s} ({s})", .{ worktree.errorMessage(err), request.directory });
        return error.ReviewUnavailable;
    };
    defer allocator.free(directory);
    const range: ?[]const u8 = switch (request.source) {
        .worktree, .interactive => null,
        .range => |value| value,
        .last_commit => last_commit.resolveRange(io, allocator, directory, executables.git) catch |err| {
            std.log.err("{s}", .{last_commit.errorMessage(err)});
            return error.ReviewUnavailable;
        },
        .pr => |number| pull_request.resolveRange(io, allocator, directory, number, executables.git) catch |err| {
            std.log.err("{s}", .{pull_request.errorMessage(err)});
            return error.ReviewUnavailable;
        },
    };
    defer switch (request.source) {
        .last_commit, .pr => if (range) |value| allocator.free(value),
        else => {},
    };
    const pr = if (request.source == .pr) request.source.pr else null;
    const result = launch(io, allocator, directory, range, pr, request.log_level, request.source == .interactive);
    reportLaunch(result, writer, directory, request.source, range) catch |err| {
        std.log.err("unable to launch rvw: {t}", .{err});
        return error.LaunchFailed;
    };
}

fn reportLaunch(result: anyerror!void, writer: *std.Io.Writer, directory: []const u8, source: Source, range: ?[]const u8) !void {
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

fn launch(
    io: std.Io,
    allocator: std.mem.Allocator,
    directory: []const u8,
    range: ?[]const u8,
    pr: ?u32,
    log_level: ?[]const u8,
    interactive: bool,
) !void {
    // Zig resolves the running executable through symlinks here. A CLI invoked
    // as /usr/local/bin/rvw therefore finds rvw-cli inside the installed app.
    const executable_dir = try std.process.executableDirPathAlloc(io, allocator);
    defer allocator.free(executable_dir);
    const bundle_path = try appBundlePath(executable_dir);
    var buffer: [14][]const u8 = undefined;
    const pr_text = if (pr) |number| try std.fmt.allocPrint(allocator, "{d}", .{number}) else null;
    defer if (pr_text) |text| allocator.free(text);
    const argv = launchArguments(&buffer, bundle_path, directory, range, pr_text, log_level, interactive);

    var child = try std.process.spawn(io, .{ .argv = argv });
    const result = try child.wait(io);
    switch (result) {
        .exited => |status| if (status != 0) return error.LaunchFailed,
        else => return error.LaunchFailed,
    }
}

fn appBundlePath(executable_dir: []const u8) ![]const u8 {
    const contents_dir = std.fs.path.dirname(executable_dir) orelse
        return error.InvalidBundleLayout;
    return std.fs.path.dirname(contents_dir) orelse
        error.InvalidBundleLayout;
}

fn launchArguments(
    buffer: *[14][]const u8,
    bundle_path: []const u8,
    directory: []const u8,
    range: ?[]const u8,
    pr: ?[]const u8,
    log_level: ?[]const u8,
    interactive: bool,
) []const []const u8 {
    buffer[0..7].* = .{
        "/usr/bin/open",
        "-n",
        bundle_path,
        "--args",
        "--rvw-cli-launch",
        "--directory",
        directory,
    };
    var count: usize = 7;
    if (range) |value| {
        buffer[7] = "--range";
        buffer[8] = value;
        count = 9;
    }
    if (pr) |value| {
        buffer[count] = "--pr";
        buffer[count + 1] = value;
        count += 2;
    }
    if (interactive) {
        buffer[count] = "--interactive";
        count += 1;
    }
    if (log_level) |value| {
        buffer[count] = "--log-level";
        buffer[count + 1] = value;
        count += 2;
    }
    return buffer[0..count];
}

test "CLI launch arguments use the worktree root for nested inputs" {
    const Repository = @import("../testing/repository.zig").Repository;
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    var repo = try Repository.init(allocator);
    defer repo.deinit();
    try repo.temporary.dir.createDirPath(io, "nested/input");
    const nested = try std.fs.path.join(allocator, &.{ repo.root, "nested/input" });
    defer allocator.free(nested);
    const original_cwd = try std.Io.Dir.cwd().openDir(io, ".", .{});
    defer original_cwd.close(io);
    try std.process.setCurrentPath(io, nested);
    defer std.process.setCurrentDir(io, original_cwd) catch unreachable;

    for ([_]Request{
        .{},
        .{ .directory = nested },
        .{ .source = .{ .range = "base..head" } },
        .{ .directory = nested, .source = .{ .range = "base..head" } },
    }) |request| {
        const range = if (request.source == .range) request.source.range else null;
        const root = try worktree.resolveRoot(io, allocator, request.directory, default_executables.git);
        defer allocator.free(root);
        var buffer: [14][]const u8 = undefined;
        const launch_args = launchArguments(&buffer, "/Applications/Rvw.app", root, range, null, null, false);
        try std.testing.expectEqualStrings("--directory", launch_args[5]);
        try std.testing.expectEqualStrings(repo.root, launch_args[6]);
        if (range) |value| {
            try expectArguments(&.{ "--range", value }, launch_args[7..]);
        } else {
            try std.testing.expectEqual(@as(usize, 7), launch_args.len);
        }
    }
}

test "CLI launch arguments target the containing app and forward the optional range" {
    try std.testing.expectEqualStrings(
        "/Applications/Rvw.app",
        try appBundlePath("/Applications/Rvw.app/Contents/MacOS"),
    );
    try std.testing.expectError(error.InvalidBundleLayout, appBundlePath("Rvw"));

    var without_range_buffer: [14][]const u8 = undefined;
    const without_range = launchArguments(
        &without_range_buffer,
        "/Applications/Rvw.app",
        "/tmp/repository",
        null,
        null,
        null,
        false,
    );
    try expectArguments(&.{
        "/usr/bin/open",
        "-n",
        "/Applications/Rvw.app",
        "--args",
        "--rvw-cli-launch",
        "--directory",
        "/tmp/repository",
    }, without_range);

    var range_buffer: [14][]const u8 = undefined;
    const with_range = launchArguments(
        &range_buffer,
        "/Applications/Rvw.app",
        "/tmp/repository",
        "main..feature",
        null,
        null,
        false,
    );
    try expectArguments(&.{
        "/usr/bin/open",
        "-n",
        "/Applications/Rvw.app",
        "--args",
        "--rvw-cli-launch",
        "--directory",
        "/tmp/repository",
        "--range",
        "main..feature",
    }, with_range);
}

fn expectArguments(expected: []const []const u8, actual: []const []const u8) !void {
    try std.testing.expectEqual(expected.len, actual.len);
    for (expected, actual) |expected_argument, actual_argument| {
        try std.testing.expectEqualStrings(expected_argument, actual_argument);
    }
}

test "native launch arguments forward logging configuration with and without range" {
    for ([_]?[]const u8{ null, "main..HEAD" }) |range| {
        for ([_][]const u8{ "debug", "", "invalid-secret" }) |level| {
            var buffer: [14][]const u8 = undefined;
            const args = launchArguments(&buffer, "/Applications/Rvw.app", "/tmp/repo", range, null, level, false);
            try std.testing.expectEqualStrings("--log-level", args[args.len - 2]);
            try std.testing.expectEqualStrings(level, args[args.len - 1]);
            if (range) |value| try std.testing.expectEqualStrings(value, args[8]);
        }
    }
}

test "native launch arguments forward the resolved range and pull request number" {
    for ([_]?[]const u8{ null, "debug" }) |level| {
        var buffer: [14][]const u8 = undefined;
        const args = launchArguments(&buffer, "/Applications/Rvw.app", "/tmp/repo", "base..head", "100", level, false);
        try std.testing.expectEqualStrings("--range", args[7]);
        try std.testing.expectEqualStrings("base..head", args[8]);
        try std.testing.expectEqualStrings("--pr", args[9]);
        try std.testing.expectEqualStrings("100", args[10]);
        try std.testing.expectEqual(@as(usize, if (level != null) 13 else 11), args.len);
    }
}

test "native launch arguments forward interactive mode and logging" {
    var buffer: [14][]const u8 = undefined;
    try expectArguments(&.{
        "/usr/bin/open", "-n",                          "/Applications/Rvw.app", "--args",      "--rvw-cli-launch",
        "--directory",   "/tmp/repository with spaces", "--interactive",         "--log-level", "debug",
    }, launchArguments(&buffer, "/Applications/Rvw.app", "/tmp/repository with spaces", null, null, "debug", true));
    const args = launchArguments(&buffer, "/Applications/Rvw.app", "/tmp/repo", null, null, null, true);
    try std.testing.expectEqual(@as(usize, 8), args.len);
    try std.testing.expectEqualStrings("--interactive", args[7]);
}

test "native launch arguments forward the resolved last-commit range" {
    const Repository = @import("../testing/repository.zig").Repository;
    var repo = try Repository.init(std.testing.allocator);
    defer repo.deinit();
    try repo.write("file.txt", "base\n");
    try repo.commit("base");
    const base = try repo.revision("HEAD");
    defer std.testing.allocator.free(base);
    try repo.write("file.txt", "head\n");
    try repo.commit("head");
    const head = try repo.revision("HEAD");
    defer std.testing.allocator.free(head);
    const expected = try std.fmt.allocPrint(std.testing.allocator, "{s}..{s}", .{ base, head });
    defer std.testing.allocator.free(expected);

    const range = try last_commit.resolveRange(std.testing.io, std.testing.allocator, repo.root, default_executables.git);
    defer std.testing.allocator.free(range);
    var buffer: [14][]const u8 = undefined;
    try expectArguments(&.{
        "/usr/bin/open", "-n",      "/Applications/Rvw.app", "--args", "--rvw-cli-launch",
        "--directory",   repo.root, "--range",               expected,
    }, launchArguments(&buffer, "/Applications/Rvw.app", repo.root, range, null, null, false));
}

test "compare URL launch uses the selected worktree and the typed range diff" {
    const Repository = @import("../testing/repository.zig").Repository;
    const GitReviewProvider = @import("../provider/review/git.zig").GitReviewProvider;
    const range_target = @import("range.zig");
    const allocator = std.testing.allocator;
    const io = std.testing.io;

    var repo = try Repository.init(allocator);
    defer repo.deinit();
    try repo.write("file.txt", "common\n");
    try repo.commit("common");
    try repo.git(&.{ "branch", "review-base" });
    try repo.git(&.{ "checkout", "-q", "-b", "feature/topic" });
    try repo.write("file.txt", "topic tip\n");
    try repo.commit("topic");
    try repo.git(&.{ "checkout", "-q", "review-base" });
    try repo.write("file.txt", "base tip\n");
    try repo.commit("base");

    try repo.temporary.dir.createDirPath(io, "nested/input");
    const nested = try std.fs.path.join(allocator, &.{ repo.root, "nested/input" });
    defer allocator.free(nested);
    const root = try worktree.resolveRoot(io, allocator, nested, default_executables.git);
    defer allocator.free(root);
    const url = "https://github.com/owner/repo/compare/review-base...feature%2Ftopic?expand=1#files";
    const range = (try range_target.normalize(allocator, url)) orelse return error.ExpectedCompareUrl;
    defer allocator.free(range);

    var buffer: [14][]const u8 = undefined;
    const args = launchArguments(&buffer, "/Applications/Rvw.app", root, range, null, null, false);
    try expectArguments(&.{ "--directory", repo.root, "--range", "review-base..feature/topic" }, args[5..]);
    var from_url = try GitReviewProvider.init(allocator, io, args[6], args[8], null, default_executables.git);
    defer from_url.deinit();
    var typed = try GitReviewProvider.init(allocator, io, repo.root, "review-base..feature/topic", null, default_executables.git);
    defer typed.deinit();

    const url_overview = try from_url.interface().getDiffOverview(io);
    const typed_overview = try typed.interface().getDiffOverview(io);
    try std.testing.expectEqualDeep(typed_overview, url_overview);
    const url_diff = try from_url.interface().getFileDiff(io, url_overview.id, "file.txt");
    const typed_diff = try typed.interface().getFileDiff(io, typed_overview.id, "file.txt");
    try std.testing.expectEqualDeep(typed_diff, url_diff);
    try std.testing.expectEqualStrings("base tip\n", url_diff.content.diff.oldFile.?.contents);
    try std.testing.expectEqualStrings("topic tip\n", url_diff.content.diff.newFile.?.contents);

    const missing_url = "https://github.com/owner/repo/compare/review-base...missing";
    const missing_range = (try range_target.normalize(allocator, missing_url)) orelse return error.ExpectedCompareUrl;
    defer allocator.free(missing_range);
    for ([_][]const u8{ "review-base..missing", missing_range }) |missing| {
        const missing_args = launchArguments(&buffer, "/Applications/Rvw.app", root, missing, null, null, false);
        try std.testing.expectError(error.InvalidRevision, GitReviewProvider.init(
            allocator,
            io,
            missing_args[6],
            missing_args[8],
            null,
            default_executables.git,
        ));
    }
}

fn writeSummary(writer: *std.Io.Writer, directory: []const u8, source: Source, range: ?[]const u8) !void {
    if (source == .interactive) {
        return writer.print("rvw: Launched review source picker\nRepository: {s}\n", .{directory});
    }
    try writer.print("rvw: Launched review window\nRepository: {s}\n", .{directory});
    const comparison = range orelse return writer.writeAll("Base:       HEAD\nTarget:     Worktree\n");
    if (std.mem.cut(u8, comparison, "..")) |parts| {
        const base, const right = parts;
        const target = std.mem.trimStart(u8, right, ".");
        if (base.len != 0 and target.len != 0) {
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
    const ids = header ++ "Base:       abc1234\nTarget:     def5678\n";
    const cases = [_]struct { Source, ?[]const u8, []const u8 }{
        .{ .worktree, null, header ++ "Base:       HEAD\nTarget:     Worktree\n" },
        .{ .interactive, null, "rvw: Launched review source picker\nRepository: /repo\n" },
        .{ .{ .range = normalized }, normalized, refs },
        .{ .{ .range = "main..feature/login" }, "main..feature/login", refs },
        .{ .last_commit, "abc1234..def5678", ids },
        .{ .{ .pr = 42 }, "abc1234..def5678", ids },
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

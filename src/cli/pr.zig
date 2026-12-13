const std = @import("std");
const zli = @import("zli");
const launch = @import("launch.zig");
const pull_request = @import("../util/pull_request.zig");

pub fn build(init: zli.InitOptions) !*zli.Command {
    const command = try zli.Command.init(init, .{
        .name = "pr",
        .description = "Review a GitHub pull request from the selected worktree's origin remote.",
        .usage = "rvw pr TARGET [options]",
    }, openReview);
    errdefer command.deinit();
    try command.addPositionalArg(.{
        .name = "TARGET",
        .description = "A PR number such as 123 or a URL such as https://github.com/owner/repo/pull/123",
        .required = true,
    });
    return command;
}

fn openReview(ctx: zli.CommandContext) !void {
    const number = parseTarget(ctx.positional_args[0]) catch {
        std.log.err("expected a positive PR number or an HTTPS GitHub pull request URL", .{});
        return error.InvalidUsage;
    };

    // Reject root review flags passed before pr, for example: rvw -i pr 123.
    var root_ctx = ctx;
    root_ctx.command = ctx.root;
    if (root_ctx.flag("interactive", bool) or root_ctx.isFlagSet("range") or root_ctx.flag("last-commit", bool)) {
        std.log.err("use --interactive, --range, and --last-commit with the root command", .{});
        return error.InvalidUsage;
    }
    try launch.openReview(ctx, .{ .pr = number });
}

fn parseTarget(value: []const u8) error{InvalidPr}!u32 {
    const scheme, const rest = std.mem.cut(u8, value, "://") orelse return pull_request.parseNumber(value);
    if (!std.ascii.eqlIgnoreCase(scheme, "https")) return error.InvalidPr;
    const authority, const path = std.mem.cutScalar(u8, rest, '/') orelse return error.InvalidPr;
    if (!std.ascii.eqlIgnoreCase(authority, "github.com") and
        !std.ascii.eqlIgnoreCase(authority, "github.com:443")) return error.InvalidPr;
    for (path) |byte| {
        if (std.ascii.isWhitespace(byte) or std.ascii.isControl(byte)) return error.InvalidPr;
    }

    const path_end = std.mem.findAny(u8, path, "?#") orelse path.len;
    var segments = std.mem.splitScalar(u8, path[0..path_end], '/');
    const owner = segments.next() orelse return error.InvalidPr;
    const repository = segments.next() orelse return error.InvalidPr;
    const route = segments.next() orelse return error.InvalidPr;
    if (!validRepositoryPart(owner) or !validRepositoryPart(repository) or !std.mem.eql(u8, route, "pull"))
        return error.InvalidPr;
    return pull_request.parseNumber(segments.next() orelse return error.InvalidPr);
}

fn validRepositoryPart(part: []const u8) bool {
    if (part.len == 0 or std.mem.eql(u8, part, ".") or std.mem.eql(u8, part, "..")) return false;
    for (part) |byte| {
        if (!std.ascii.isAlphanumeric(byte) and byte != '-' and byte != '_' and byte != '.') return false;
    }
    return true;
}

test "PR targets accept numbers and GitHub pull request links" {
    for ([_][]const u8{
        "42",
        "https://github.com/owner/repo/pull/42",
        "https://github.com/owner/repo/pull/42/changes",
        "https://github.com/owner/repo/pull/42/commits/123abc",
        "https://github.com/owner/repo/pull/42?tab=files#discussion_r123",
        "HTTPS://GitHub.Com:443/owner-name/repo_name.js/pull/42/",
    }) |target| {
        try std.testing.expectEqual(@as(u32, 42), try parseTarget(target));
    }
    try std.testing.expectEqual(std.math.maxInt(u32), try parseTarget("4294967295"));
    try std.testing.expectEqual(std.math.maxInt(u32), try parseTarget("https://github.com/owner/repo/pull/4294967295"));
}

test "PR targets reject invalid numbers and malformed or unrelated URLs" {
    for ([_][]const u8{
        "0",
        "4294967296",
        "http://github.com/owner/repo/pull/42",
        "https://github.com.example/owner/repo/pull/42",
        "https://user@github.com/owner/repo/pull/42",
        "https://github.com:444/owner/repo/pull/42",
        "https://github.com//repo/pull/42",
        "https://github.com/owner/../pull/42",
        "https://github.com/owner/repo/issues/42",
        "https://github.com/owner/repo/pull/?n=42",
        "https://github.com/owner/repo/pull/42changes",
        "https://github.com/owner/repo/pull/0/changes",
        "https://github.com/owner/repo/pull/4294967296",
    }) |target| {
        try std.testing.expectError(error.InvalidPr, parseTarget(target));
    }
}

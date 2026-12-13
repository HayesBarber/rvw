const std = @import("std");
const zli = @import("zli");
const build_options = @import("build_options");
const launch = @import("launch.zig");
const pr = @import("pr.zig");
const range_target = @import("range.zig");

pub fn run(init: std.process.Init) u8 {
    var stdout_buffer: [4096]u8 = undefined;
    var stderr_buffer: [1024]u8 = undefined;
    var stdin_buffer: [1024]u8 = undefined;
    var stdout = std.Io.File.Writer.init(.stdout(), init.io, &stdout_buffer);
    var stderr = std.Io.File.Writer.init(.stderr(), init.io, &stderr_buffer);
    var stdin = std.Io.File.Reader.init(.stdin(), init.io, &stdin_buffer);

    const root = build(.{
        .io = init.io,
        .allocator = init.gpa,
        .environ_map = init.environ_map,
        .writer = &stdout.interface,
        .error_writer = &stderr.interface,
        .reader = &stdin.interface,
    }) catch |err| {
        std.log.err("unable to set up the CLI: {t}", .{err});
        return 1;
    };
    defer root.deinit();

    var args = init.minimal.args.iterateAllocator(init.gpa) catch |err| {
        std.log.err("unable to read command-line arguments: {t}", .{err});
        return 1;
    };
    defer args.deinit();

    const status: u8 = if (root.execute(&args, .{})) |_| 0 else |err| switch (err) {
        error.InvalidUsage,
        error.InvalidBooleanValue,
        error.InvalidFlagValue,
        error.InvalidFlagNegation,
        error.InvalidFlagShortcut,
        error.MissingArgs,
        error.MissingFlagValue,
        error.TooManyArgs,
        error.UnknownCommand,
        error.UnknownFlag,
        error.ReviewUnavailable,
        => 2,
        error.LaunchFailed => 1,
        else => block: {
            stderr.interface.print("error: unable to run the CLI: {t}\n", .{err}) catch {};
            break :block 1;
        },
    };

    stdout.interface.flush() catch |err| {
        std.log.err("unable to write CLI output: {t}", .{err});
        return 1;
    };
    stderr.interface.flush() catch return 1;
    return status;
}

fn build(init: zli.InitOptions) !*zli.Command {
    const root = try zli.Command.init(init, .{
        .name = "rvw",
        .description = "Open a code review in Rvw.",
        .usage = "rvw [options] [command]",
    }, openReview);
    errdefer root.deinit();

    try root.addFlags(&.{
        .{ .name = "directory", .description = "Select a directory in a Git worktree.", .type = .String, .default_value = .{ .String = "." }, .persistent = true },
        .{ .name = "log-level", .description = "Set the log level to error, warning, info, or debug.", .type = .String, .default_value = .{ .String = "" }, .persistent = true },
        .{ .name = "interactive", .shortcut = "i", .description = "Open the review source picker.", .type = .Bool, .default_value = .{ .Bool = false } },
        .{ .name = "range", .shortcut = "r", .description = "Review BASE..HEAD or https://github.com/OWNER/REPO/compare/BASE...HEAD.", .type = .String, .default_value = .{ .String = "" } },
        .{ .name = "last-commit", .shortcut = "l", .description = "Review HEAD against its first parent.", .type = .Bool, .default_value = .{ .Bool = false } },
        .{ .name = "version", .shortcut = "v", .description = "Show the Rvw version.", .type = .Bool, .default_value = .{ .Bool = false } },
    });

    const pr_command = try pr.build(init);
    errdefer pr_command.deinit();
    try root.addCommand(pr_command);
    return root;
}

fn openReview(ctx: zli.CommandContext) !void {
    if (ctx.flag("version", bool)) {
        try ctx.writer.print("rvw {s}\n", .{build_options.version});
        return;
    }

    const interactive = ctx.flag("interactive", bool);
    const last_commit = ctx.flag("last-commit", bool);
    const has_range = ctx.isFlagSet("range");
    if ((interactive and (last_commit or has_range)) or (last_commit and has_range)) {
        std.log.err("use only one of --interactive, --range, and --last-commit", .{});
        return error.InvalidUsage;
    }
    const range = ctx.flag("range", []const u8);
    if (has_range and range.len == 0) {
        std.log.err("the commit range cannot be empty", .{});
        return error.InvalidUsage;
    }
    const url_range = range_target.normalize(ctx.allocator, range) catch |err| switch (err) {
        error.InvalidGitHubUrl => {
            std.log.err("expected an HTTPS GitHub compare URL with base and head revisions", .{});
            return error.InvalidUsage;
        },
        error.OutOfMemory => return err,
    };
    defer if (url_range) |value| ctx.allocator.free(value);

    const source: launch.Source = if (interactive)
        .interactive
    else if (last_commit)
        .last_commit
    else if (has_range)
        .{ .range = url_range orelse range }
    else
        .worktree;
    try launch.openReview(ctx, source);
}

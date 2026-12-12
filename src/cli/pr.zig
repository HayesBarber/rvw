const std = @import("std");
const zli = @import("zli");
const launch = @import("launch.zig");
const pull_request = @import("../util/pull_request.zig");

pub fn build(init: zli.InitOptions) !*zli.Command {
    const command = try zli.Command.init(init, .{
        .name = "pr",
        .description = "Open a GitHub pull request review.",
        .usage = "rvw pr NUMBER [options]",
    }, openReview);
    errdefer command.deinit();
    try command.addPositionalArg(.{
        .name = "NUMBER",
        .description = "GitHub pull request number.",
        .required = true,
    });
    return command;
}

fn openReview(ctx: zli.CommandContext) !void {
    const number = pull_request.parseNumber(ctx.positional_args[0]) catch |err| {
        std.log.err("{s}", .{pull_request.errorMessage(err)});
        return error.InvalidUsage;
    };

    // Reject root review flags passed before pr, for example: rvw -i pr 123.
    var root_ctx = ctx;
    root_ctx.command = ctx.root;
    if (root_ctx.flag("interactive", bool) or root_ctx.isFlagSet("range") or root_ctx.flag("last-commit", bool)) {
        std.log.err("use --interactive, --range, and --last-commit with the root command", .{});
        return error.InvalidUsage;
    }
    try launch.runCommand(ctx, .{ .pr = number });
}

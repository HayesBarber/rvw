const zli = @import("zli");
const options = @import("options.zig");
const pull_request = @import("../util/pull_request.zig");

pub fn build(init: zli.InitOptions) !*zli.Command {
    const command = try zli.Command.init(init, .{
        .name = "pr",
        .description = "Open a GitHub pull request review.",
        .usage = "rvw pr NUMBER [options]",
    }, openReview);
    errdefer command.deinit();
    // The handler checks for a missing number so it can print brief usage.
    try command.addPositionalArg(.{
        .name = "NUMBER",
        .description = "Required GitHub pull request number.",
        .required = false,
    });
    return command;
}

fn openReview(ctx: zli.CommandContext) !void {
    const text = ctx.getArg("NUMBER") orelse return options.usageError(ctx, "Missing pull request number.");
    const number = pull_request.parseNumber(text) catch |err| return options.usageError(ctx, pull_request.errorMessage(err));

    // zli can parse root-only flags before it reaches a subcommand.
    var root_ctx = ctx;
    root_ctx.command = ctx.root;
    if (root_ctx.flag("interactive", bool) or root_ctx.isFlagSet("range") or root_ctx.flag("last-commit", bool)) {
        return options.usageError(ctx, "Use --interactive, --range, and --last-commit with the root command.");
    }
    try options.launchReview(ctx, .{ .pr = number });
}

const zli = @import("zli");
const launch = @import("launch.zig");
const log = @import("../log/log.zig");

pub fn usageError(ctx: zli.CommandContext, message: []const u8) !void {
    const stderr = ctx.command.init_options.error_writer orelse ctx.writer;
    try stderr.print("error: {s}\n", .{message});
    try printUsage(ctx);
    return error.InvalidUsage;
}

pub fn launchReview(ctx: zli.CommandContext, source: launch.Source) !void {
    const directory = ctx.flag("directory", []const u8);
    if (directory.len == 0) return usageError(ctx, "The directory cannot be empty.");

    const level = ctx.flag("log-level", []const u8);
    const log_level = if (ctx.isFlagSet("log-level")) level else null;
    if (log_level) |value| {
        if (log.Level.parse(value) == null) return usageError(ctx, log.invalid_level_message);
    }
    const home = if (ctx.environ_map) |environ| environ.get("HOME") else null;

    switch (launch.run(ctx.io, ctx.allocator, home, .{
        .directory = directory,
        .log_level = log_level,
        .source = source,
    })) {
        .success => {},
        .failure => return error.LaunchFailed,
        .invalid_review => return error.ReviewUnavailable,
        .unavailable_pr => {
            try printUsage(ctx);
            return error.ReviewUnavailable;
        },
    }
}

fn printUsage(ctx: zli.CommandContext) !void {
    if (ctx.command.cmd_options.usage) |usage| {
        const stderr = ctx.command.init_options.error_writer orelse ctx.writer;
        try stderr.print("Usage: {s}\n", .{usage});
    }
}

const std = @import("std");
const pull_request = @import("util/pull_request.zig");
const launcher = @import("cli/launch.zig");
const log = @import("log/log.zig");
const build_options = @import("build_options");

const usage =
    \\usage: rvw [DIR] [-i | --interactive | -r RANGE | --range RANGE | -l | --last-commit | --pr NUMBER] [--log-level LEVEL]
    \\       rvw -h | --help
    \\       rvw -v | --version
    \\
;

const Options = struct {
    directory: []const u8 = ".",
    range: ?[]const u8 = null,
    last_commit: bool = false,
    log_level: ?[]const u8 = null,
    pr: ?u32 = null,
    interactive: bool = false,
};

const Command = union(enum) {
    help,
    version,
    launch: Options,
};

const ParseError = error{
    DuplicateTarget,
    DuplicateLastCommit,
    DuplicateInteractive,
    InteractiveSourceConflict,
    MissingPr,
    InvalidPr,
    DuplicateDirectory,
    DuplicateRange,
    DuplicateLogLevel,
    MissingLogLevel,
    InvalidLogLevel,
    EmptyRange,
    MissingRange,
    UnknownArgument,
};

pub fn main(init: std.process.Init) u8 {
    const allocator = init.arena.allocator();
    const args = init.minimal.args.toSlice(allocator) catch |err| {
        std.log.err("unable to read command-line arguments: {t}", .{err});
        return 1;
    };
    const command = parseArgs(args) catch |err| {
        std.log.err("{s}", .{parseErrorMessage(err)});
        std.Io.File.stderr().writeStreamingAll(init.io, usage) catch {};
        return 2;
    };

    const options = switch (command) {
        .help => {
            std.Io.File.stdout().writeStreamingAll(init.io, usage) catch |err| {
                std.log.err("unable to write help: {t}", .{err});
                return 1;
            };
            return 0;
        },
        .version => {
            var buffer: [128]u8 = undefined;
            const message = std.fmt.bufPrint(&buffer, "rvw {s}\n", .{build_options.version}) catch |err| {
                std.log.err("unable to write version: {t}", .{err});
                return 1;
            };
            std.Io.File.stdout().writeStreamingAll(init.io, message) catch |err| {
                std.log.err("unable to write version: {t}", .{err});
                return 1;
            };
            return 0;
        },
        .launch => |options| options,
    };

    const source: launcher.Source = if (options.pr) |number| .{ .pr = number } else if (options.last_commit) .last_commit else if (options.interactive) .interactive else if (options.range) |range| .{ .range = range } else .worktree;
    return switch (launcher.run(init.io, allocator, init.environ_map.get("HOME"), .{
        .directory = options.directory,
        .log_level = options.log_level,
        .source = source,
    })) {
        .success => 0,
        .failure => 1,
        .invalid_review => 2,
        .unavailable_pr => block: {
            std.Io.File.stderr().writeStreamingAll(init.io, usage) catch {};
            break :block 2;
        },
    };
}

fn parseArgs(args: []const []const u8) ParseError!Command {
    var options: Options = .{};
    var has_directory = false;
    var has_range = false;
    var positional_only = false;
    var index: usize = 1;

    while (index < args.len) : (index += 1) {
        const argument = args[index];
        if (!positional_only and
            (std.mem.eql(u8, argument, "-h") or std.mem.eql(u8, argument, "--help")))
        {
            return .help;
        }
        if (!positional_only and
            (std.mem.eql(u8, argument, "-v") or std.mem.eql(u8, argument, "--version")))
        {
            return .version;
        }
        if (!positional_only and std.mem.eql(u8, argument, "--")) {
            positional_only = true;
            continue;
        }
        if (!positional_only and
            (std.mem.eql(u8, argument, "-i") or std.mem.eql(u8, argument, "--interactive")))
        {
            if (options.interactive) return error.DuplicateInteractive;
            if (has_range or options.last_commit or options.pr != null) return error.InteractiveSourceConflict;
            options.interactive = true;
            continue;
        }
        if (!positional_only and
            (std.mem.eql(u8, argument, "-r") or std.mem.eql(u8, argument, "--range")))
        {
            if (options.interactive) return error.InteractiveSourceConflict;
            if (options.pr != null or options.last_commit) return error.DuplicateTarget;
            if (has_range) return error.DuplicateRange;
            index += 1;
            if (index == args.len) return error.MissingRange;
            if (args[index].len == 0) return error.EmptyRange;
            options.range = args[index];
            has_range = true;
            continue;
        }
        if (!positional_only and
            (std.mem.eql(u8, argument, "-l") or std.mem.eql(u8, argument, "--last-commit")))
        {
            if (options.interactive) return error.InteractiveSourceConflict;
            if (options.last_commit) return error.DuplicateLastCommit;
            if (has_range or options.pr != null) return error.DuplicateTarget;
            options.last_commit = true;
            continue;
        }
        if (!positional_only and std.mem.eql(u8, argument, "--pr")) {
            if (options.interactive) return error.InteractiveSourceConflict;
            if (has_range or options.pr != null or options.last_commit) return error.DuplicateTarget;
            index += 1;
            if (index == args.len) return error.MissingPr;
            options.pr = try pull_request.parseNumber(args[index]);
            continue;
        }
        if (!positional_only and std.mem.eql(u8, argument, "--log-level")) {
            if (options.log_level != null) return error.DuplicateLogLevel;
            index += 1;
            if (index == args.len) return error.MissingLogLevel;
            if (log.Level.parse(args[index]) == null) return error.InvalidLogLevel;
            options.log_level = args[index];
            continue;
        }
        if (!positional_only and std.mem.startsWith(u8, argument, "-")) {
            return error.UnknownArgument;
        }
        if (has_directory) return error.DuplicateDirectory;
        options.directory = argument;
        has_directory = true;
    }

    return .{ .launch = options };
}

fn parseErrorMessage(err: ParseError) []const u8 {
    return switch (err) {
        error.DuplicateTarget => "provide only one of --range, --last-commit (-l), or --pr",
        error.DuplicateLastCommit => "--last-commit (-l) may only be provided once",
        error.DuplicateInteractive => "--interactive (-i) may only be provided once",
        error.InteractiveSourceConflict => "--interactive (-i) cannot be combined with --range (-r), --last-commit (-l), or --pr",
        error.MissingPr => "missing value for --pr",
        error.InvalidPr => pull_request.errorMessage(error.InvalidPr),
        error.DuplicateDirectory => "only one directory may be provided",
        error.DuplicateRange => "the commit range may only be provided once",
        error.EmptyRange => "the commit range cannot be empty",
        error.MissingRange => "missing value for commit range",
        error.DuplicateLogLevel => "--log-level may only be provided once",
        error.MissingLogLevel => "missing value for --log-level",
        error.InvalidLogLevel => log.invalid_level_message,
        error.UnknownArgument => "unknown command-line argument",
    };
}

test "CLI parsing preserves directory, range, help, and positional-only arguments" {
    const defaults = (try parseArgs(&.{"rvw"})).launch;
    try std.testing.expectEqualStrings(".", defaults.directory);
    try std.testing.expect(defaults.range == null);

    const explicit = (try parseArgs(&.{
        "rvw",
        "--range",
        "main..feature",
        "repository",
    })).launch;
    try std.testing.expectEqualStrings("repository", explicit.directory);
    try std.testing.expectEqualStrings("main..feature", explicit.range.?);

    const positional = (try parseArgs(&.{ "rvw", "--", "-review" })).launch;
    try std.testing.expectEqualStrings("-review", positional.directory);

    try std.testing.expect((try parseArgs(&.{ "rvw", "--help" })) == .help);
    try std.testing.expect((try parseArgs(&.{ "rvw", "repository", "-h" })) == .help);
    try std.testing.expect((try parseArgs(&.{ "rvw", "--version" })) == .version);
    try std.testing.expect((try parseArgs(&.{ "rvw", "-v" })) == .version);
    try std.testing.expect((try parseArgs(&.{ "rvw", "repository", "--version" })) == .version);
    try std.testing.expect(build_options.version.len > 0);
}

test "CLI parsing rejects ambiguous and incomplete launch arguments" {
    const Case = struct {
        arguments: []const []const u8,
        expected: ParseError,
    };
    const cases = [_]Case{
        .{ .arguments = &.{ "rvw", "one", "two" }, .expected = error.DuplicateDirectory },
        .{ .arguments = &.{ "rvw", "-r", "a..b", "--range", "b..c" }, .expected = error.DuplicateRange },
        .{ .arguments = &.{ "rvw", "--range" }, .expected = error.MissingRange },
        .{ .arguments = &.{ "rvw", "--range", "" }, .expected = error.EmptyRange },
        .{ .arguments = &.{ "rvw", "--log-level", "bogus" }, .expected = error.InvalidLogLevel },
        .{ .arguments = &.{ "rvw", "--unknown" }, .expected = error.UnknownArgument },
    };
    for (cases) |case| {
        try std.testing.expectError(case.expected, parseArgs(case.arguments));
        try std.testing.expect(parseErrorMessage(case.expected).len > 0);
    }
    try std.testing.expect(std.mem.indexOf(u8, parseErrorMessage(error.InvalidLogLevel), "warn") != null);
}

test "interactive forms accept optional paths and logging" {
    try std.testing.expect(!(try parseArgs(&.{"rvw"})).launch.interactive);
    for ([_][]const u8{ "-i", "--interactive" }) |flag| {
        const defaults = (try parseArgs(&.{ "rvw", flag })).launch;
        try std.testing.expect(defaults.interactive);
        try std.testing.expectEqualStrings(".", defaults.directory);
        for ([_][]const []const u8{
            &.{ "rvw", "/tmp/repository with spaces", flag, "--log-level", "debug" },
            &.{ "rvw", flag, "--log-level", "debug", "/tmp/repository with spaces" },
            &.{ "rvw", "--log-level", "debug", flag, "/tmp/repository with spaces" },
        }) |args| {
            const options = (try parseArgs(args)).launch;
            try std.testing.expect(options.interactive);
            try std.testing.expect(options.range == null and options.pr == null and !options.last_commit);
            try std.testing.expectEqualStrings("/tmp/repository with spaces", options.directory);
            try std.testing.expectEqualStrings("debug", options.log_level.?);
        }
    }
}

test "interactive forms reject repeated options and explicit sources in either order" {
    for ([_][]const u8{ "-i", "--interactive" }) |flag| {
        for ([_][]const u8{ "-i", "--interactive" }) |repeat| {
            try std.testing.expectError(error.DuplicateInteractive, parseArgs(&.{ "rvw", flag, repeat }));
        }
        for ([_][]const u8{ "-r", "--range", "--pr" }) |source| {
            const value = if (std.mem.eql(u8, source, "--pr")) "100" else "base..head";
            try std.testing.expectError(error.InteractiveSourceConflict, parseArgs(&.{ "rvw", flag, source, value }));
            try std.testing.expectError(error.InteractiveSourceConflict, parseArgs(&.{ "rvw", source, value, flag }));
        }
        for ([_][]const u8{ "-l", "--last-commit" }) |source| {
            try std.testing.expectError(error.InteractiveSourceConflict, parseArgs(&.{ "rvw", flag, source }));
            try std.testing.expectError(error.InteractiveSourceConflict, parseArgs(&.{ "rvw", source, flag }));
        }
    }
}

test "interactive parsing preserves help version and positional-only arguments" {
    for ([_][]const u8{ "-i", "--interactive" }) |flag| {
        for ([_][]const u8{ "-h", "--help" }) |help| {
            try std.testing.expect((try parseArgs(&.{ "rvw", flag, help })) == .help);
            try std.testing.expect((try parseArgs(&.{ "rvw", help, flag })) == .help);
        }
        for ([_][]const u8{ "-v", "--version" }) |version| {
            try std.testing.expect((try parseArgs(&.{ "rvw", flag, version })) == .version);
            try std.testing.expect((try parseArgs(&.{ "rvw", version, flag })) == .version);
        }
        const positional = (try parseArgs(&.{ "rvw", "--", flag })).launch;
        try std.testing.expect(!positional.interactive);
        try std.testing.expectEqualStrings(flag, positional.directory);
        const interactive = (try parseArgs(&.{ "rvw", flag, "--", "--range" })).launch;
        try std.testing.expect(interactive.interactive);
        try std.testing.expectEqualStrings("--range", interactive.directory);
    }
}

test "public log-level option validates values and rejects missing or duplicate options" {
    for ([_][]const u8{ "debug", "info", "warning", "warn", "error", "err" }) |value| {
        const options = (try parseArgs(&.{ "rvw", "--log-level", value, "/tmp/repo", "--range", "main..HEAD" })).launch;
        try std.testing.expectEqualStrings(value, options.log_level.?);
        try std.testing.expectEqualStrings("main..HEAD", options.range.?);
        try std.testing.expectEqualStrings("/tmp/repo", options.directory);
    }
    for ([_][]const u8{ "", "invalid", "ERROR", " info" }) |value| {
        try std.testing.expectError(error.InvalidLogLevel, parseArgs(&.{ "rvw", "--log-level", value }));
    }
    try std.testing.expectError(error.MissingLogLevel, parseArgs(&.{ "rvw", "--log-level" }));
    try std.testing.expectError(error.DuplicateLogLevel, parseArgs(&.{ "rvw", "--log-level", "info", "--log-level", "debug" }));
    const positional = (try parseArgs(&.{ "rvw", "--", "--log-level" })).launch;
    try std.testing.expect(positional.log_level == null);
}

test "CLI accepts PR targets and rejects ambiguous or invalid targets" {
    const options = (try parseArgs(&.{ "rvw", "--pr", "100", "repository" })).launch;
    try std.testing.expectEqual(@as(?u32, 100), options.pr);
    try std.testing.expectEqualStrings("repository", options.directory);
    try std.testing.expectError(error.MissingPr, parseArgs(&.{ "rvw", "--pr" }));
    for ([_][]const u8{ "", "0", "-1", "abc", "4294967296" }) |value| {
        try std.testing.expectError(error.InvalidPr, parseArgs(&.{ "rvw", "--pr", value }));
    }
    for ([_][]const []const u8{
        &.{ "rvw", "--pr", "1", "--range", "a..b" },
        &.{ "rvw", "--range", "a..b", "--pr", "1" },
        &.{ "rvw", "--pr", "1", "--pr", "2" },
    }) |args| try std.testing.expectError(error.DuplicateTarget, parseArgs(args));
}

test "CLI last-commit forms accept directories" {
    for ([_][]const u8{ "-l", "--last-commit" }) |flag| {
        const defaults = (try parseArgs(&.{ "rvw", flag })).launch;
        try std.testing.expect(defaults.last_commit);
        try std.testing.expectEqualStrings(".", defaults.directory);
        for ([_][]const []const u8{
            &.{ "rvw", "/tmp/repo", flag },
            &.{ "rvw", flag, "/tmp/repo" },
        }) |args| {
            const options = (try parseArgs(args)).launch;
            try std.testing.expect(options.last_commit);
            try std.testing.expect(options.range == null);
            try std.testing.expectEqualStrings("/tmp/repo", options.directory);
        }
    }
    const positional = (try parseArgs(&.{ "rvw", "--", "-l" })).launch;
    try std.testing.expect(!positional.last_commit);
    try std.testing.expectEqualStrings("-l", positional.directory);
}

test "CLI rejects repeated last-commit forms and conflicting targets in either order" {
    for ([_][]const u8{ "-l", "--last-commit" }) |flag| {
        for ([_][]const u8{ "-l", "--last-commit" }) |repeat| {
            try std.testing.expectError(error.DuplicateLastCommit, parseArgs(&.{ "rvw", flag, repeat }));
        }
        for ([_][]const u8{ "-r", "--range", "--pr" }) |target| {
            const value = if (std.mem.eql(u8, target, "--pr")) "100" else "base..head";
            try std.testing.expectError(error.DuplicateTarget, parseArgs(&.{ "rvw", flag, target, value }));
            try std.testing.expectError(error.DuplicateTarget, parseArgs(&.{ "rvw", target, value, flag }));
        }
    }
    try std.testing.expect(std.mem.indexOf(u8, parseErrorMessage(error.DuplicateLastCommit), "once") != null);
}

test {
    _ = launcher;
}

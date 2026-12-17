const std = @import("std");

pub const maximum_output_size = 4 * 1024 * 1024;
pub const maximum_matches = 1000;

pub const Output = struct {
    bytes: []const u8,
    truncated: bool,
};

pub fn run(allocator: std.mem.Allocator, io: std.Io, directory: []const u8, argv: []const []const u8, limit: usize) !Output {
    var root = std.Io.Dir.cwd().openDir(io, directory, .{}) catch return error.SearchFailed;
    defer root.close(io);
    var child = std.process.spawn(io, .{
        .argv = argv,
        .cwd = .{ .dir = root },
        .stdin = .ignore,
        .stdout = .pipe,
        .stderr = .pipe,
    }) catch |err| switch (err) {
        error.FileNotFound, error.AccessDenied, error.InvalidExe => return error.SearchUnavailable,
        else => return error.SearchFailed,
    };
    defer stopSearch(&child, io);

    var buffer: std.Io.File.MultiReader.Buffer(2) = undefined;
    var reader: std.Io.File.MultiReader = undefined;
    reader.init(allocator, io, buffer.toStreams(), &.{ child.stdout.?, child.stderr.? });
    defer reader.deinit();
    var truncated = false;
    while (reader.fill(4096, .none)) |_| {
        if (reader.reader(1).buffered().len > 4096) return error.SearchFailed;
        if (reader.reader(0).buffered().len > limit) {
            truncated = true;
            break;
        }
    } else |err| switch (err) {
        error.EndOfStream => {},
        else => return error.SearchFailed,
    }
    if (!truncated) {
        reader.checkAnyError() catch return error.SearchFailed;
        const term = child.wait(io) catch return error.SearchFailed;
        switch (term) {
            .exited => |code| if (code != 0 and code != 1) return error.SearchFailed,
            else => return error.SearchFailed,
        }
    }
    const output = reader.reader(0).buffered();
    return .{ .bytes = try allocator.dupe(u8, output[0..@min(output.len, limit)]), .truncated = truncated };
}

fn stopSearch(child: *std.process.Child, io: std.Io) void {
    // Zig 0.16 Child.kill sends SIGTERM, then waits. A child started from a
    // macOS DispatchQueue inherits blocked SIGTERM and cannot exit that way.
    // Search output is already complete or rejected here; force termination
    // before Child.kill reaps the process and closes its pipes.
    if (@import("builtin").os.tag != .windows) {
        if (child.id) |pid| std.posix.kill(pid, .KILL) catch {};
    }
    child.kill(io);
}

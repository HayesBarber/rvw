const std = @import("std");
const model = @import("../../app/model.zig");
const process = @import("../../util/git_process.zig");
const content = @import("../diff/git/content.zig");

const Allocator = std.mem.Allocator;
const Io = std.Io;

pub const CommitFiles = struct {
    const Entry = struct {
        mode: u32,
        object: []const u8,
    };

    arena: std.heap.ArenaAllocator,
    root: []const u8,
    executable: []const u8,
    paths: []const []const u8,
    entries: std.StringHashMapUnmanaged(Entry),
    mutex: Io.Mutex = .init,

    pub fn init(backing_allocator: Allocator, io: Io, root: []const u8, target: []const u8, executable: []const u8) !CommitFiles {
        var arena = std.heap.ArenaAllocator.init(backing_allocator);
        errdefer arena.deinit();
        const allocator = arena.allocator();
        const output = try process.run(
            allocator,
            io,
            &.{ executable, "-C", root, "ls-tree", "-r", "-z", "--full-tree", target },
            process.maximum_metadata_size,
        );
        var paths: std.ArrayList([]const u8) = .empty;
        var entries: std.StringHashMapUnmanaged(Entry) = .empty;
        var records = std.mem.splitScalar(u8, output, 0);
        while (records.next()) |record| {
            if (record.len == 0) continue;
            const separator = std.mem.indexOfScalar(u8, record, '\t') orelse return error.GitCommandFailed;
            const path = record[separator + 1 ..];
            if (path.len == 0 or !std.unicode.utf8ValidateSlice(path)) return error.UnsupportedPath;
            var fields = std.mem.splitScalar(u8, record[0..separator], ' ');
            const mode = std.fmt.parseInt(u32, fields.first(), 8) catch return error.GitCommandFailed;
            _ = fields.next() orelse return error.GitCommandFailed;
            const object = fields.next() orelse return error.GitCommandFailed;
            if (object.len == 0 or fields.next() != null) return error.GitCommandFailed;
            try paths.append(allocator, path);
            try entries.putNoClobber(allocator, path, .{ .mode = mode, .object = object });
        }
        return .{
            .arena = arena,
            .root = root,
            .executable = executable,
            .paths = try paths.toOwnedSlice(allocator),
            .entries = entries,
        };
    }

    pub fn deinit(self: *CommitFiles) void {
        self.arena.deinit();
    }

    pub fn getFile(self: *CommitFiles, io: Io, path: []const u8) !model.FileContent {
        const entry = self.entries.getEntry(path) orelse return error.UnknownFile;
        if (content.unavailableMode(entry.value_ptr.mode)) |reason| return content.unavailable(reason);

        const backing_allocator = self.arena.child_allocator;
        const result = process.runResult(
            backing_allocator,
            io,
            &.{ self.executable, "-C", self.root, "cat-file", "blob", entry.value_ptr.object },
            content.maximum_text_size,
        ) catch |err| switch (err) {
            error.GitOutputTooLarge => return content.unavailable(.too_large),
            else => return err,
        };
        defer backing_allocator.free(result.stdout);
        if (!process.exitedSuccessfully(result.term)) return error.GitCommandFailed;
        return switch (content.classify(entry.key_ptr.*, result.stdout)) {
            .unavailable => |reason| content.unavailable(reason),
            .contents => |file| blk: {
                self.mutex.lockUncancelable(io);
                defer self.mutex.unlock(io);
                const owned_bytes = try self.arena.allocator().dupe(u8, file.contents);
                break :blk .{ .file = .{ .file = .{ .name = file.name, .contents = owned_bytes } } };
            },
        };
    }
};

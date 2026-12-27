const std = @import("std");
const model = @import("../../app/model.zig");

pub const Scope = enum { repository, file };

/// Repository search takes a directory and returns a limited list of matching
/// lines. File search takes a snapshot and returns all spans in split-row order.
pub fn TextSearchProvider(comptime scope: Scope) type {
    const Target = if (scope == .file) model.FileContent else []const u8;
    const Result = if (scope == .file) model.FileSearchResult else model.TextSearchResult;

    return struct {
        context: *anyopaque,
        vtable: *const VTable,

        pub const VTable = struct {
            search: *const fn (*anyopaque, std.Io, Target, []const u8) anyerror!Result,
        };

        /// The caller must release each result with result.deinit() after use.
        pub fn search(self: @This(), io: std.Io, target: Target, query: []const u8) !Result {
            if (!model.validTextSearchQuery(query)) return error.InvalidSearchQuery;
            if (scope == .file and target == .unavailable) return error.UnknownFile;
            if (query.len == 0) return if (scope == .file) .{} else .{ .matches = &.{}, .truncated = false };
            return self.vtable.search(self.context, io, target, query);
        }
    };
}

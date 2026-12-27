const std = @import("std");
const model = @import("../../app/model.zig");

pub const TextSearchProvider = struct {
    context: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        search: *const fn (*anyopaque, std.Io, []const u8, []const u8) anyerror!model.TextSearchResult,
    };

    /// The caller must release each result with result.deinit() after use.
    pub fn search(self: TextSearchProvider, io: std.Io, directory: []const u8, query: []const u8) !model.TextSearchResult {
        if (!model.validTextSearchQuery(query)) return error.InvalidSearchQuery;
        if (query.len == 0) return .{ .matches = &.{}, .truncated = false };
        return self.vtable.search(self.context, io, directory, query);
    }
};

/// Search the loaded snapshot. Each result identifies a side, line, and all
/// occurrences on that line. The caller releases the result with deinit().
pub const FileSearchProvider = struct {
    context: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        search: *const fn (*anyopaque, model.FileContent, []const u8) anyerror!model.FileSearchResult,
    };

    pub fn search(self: FileSearchProvider, content: model.FileContent, query: []const u8) !model.FileSearchResult {
        if (!model.validTextSearchQuery(query)) return error.InvalidSearchQuery;
        if (content == .unavailable) return error.UnknownFile;
        if (query.len == 0) return .{};
        return self.vtable.search(self.context, content, query);
    }
};

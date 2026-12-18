const std = @import("std");
const model = @import("../../app/model.zig");
const utf16Offset = @import("highlight.zig").utf16Offset;

pub fn spans(allocator: std.mem.Allocator, line: []const u8, query: []const u8, count: usize) ![]model.TextSearchSpan {
    if (count == 0) return &.{};
    const result = try allocator.alloc(model.TextSearchSpan, count);
    errdefer allocator.free(result);
    const width = try utf16Offset(query, query.len);
    var byte_offset: usize = 0;
    var utf16_offset: usize = 0;
    for (result) |*span| {
        const start = std.mem.indexOfPos(u8, line, byte_offset, query).?;
        utf16_offset += try utf16Offset(line[byte_offset..start], start - byte_offset);
        span.* = .{ .start = utf16_offset, .end = utf16_offset + width };
        utf16_offset += width;
        byte_offset = start + query.len;
    }
    return result;
}

pub fn nextLine(remaining: *[]const u8) ?[]const u8 {
    if (remaining.len == 0) return null;
    if (std.mem.indexOfScalar(u8, remaining.*, '\n')) |end| {
        const line = remaining.*[0..end];
        remaining.* = remaining.*[end + 1 ..];
        return if (std.mem.endsWith(u8, line, "\r")) line[0 .. line.len - 1] else line;
    }
    const line = remaining.*;
    remaining.* = "";
    return line;
}

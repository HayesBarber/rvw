const std = @import("std");
const Snapshot = @import("interface.zig").Snapshot;

const Allocator = std.mem.Allocator;

/// A type name paired with the description shown in the exported legend.
pub const Description = struct {
    name: []const u8,
    description: []const u8,
};

const built_in_descriptions = [_]Description{
    .{ .name = "ISSUE", .description = "Must fix" },
    .{ .name = "QUESTION", .description = "Needs clarification" },
    .{ .name = "NITPICK", .description = "Optional improvement" },
};

/// Returns the ordered descriptions used to build the copied Markdown legend.
/// Strings borrow from the snapshot or the built-in constants. The caller owns
/// the returned slice, including when type descriptions are disabled.
pub fn descriptions(allocator: Allocator, snapshot: Snapshot) Allocator.Error![]Description {
    if (!showTypeDescriptions(snapshot)) return try allocator.alloc(Description, 0);

    var result: std.ArrayList(Description) = .empty;
    errdefer result.deinit(allocator);
    if (configuredTypes(snapshot)) |types| {
        for (types) |type_value| {
            const entry = type_value.object;
            const name = entry.get("name").?.string;
            const description = if (entry.get("description")) |value|
                value.string
            else
                builtInDescription(name);
            try result.append(allocator, .{ .name = name, .description = description });
        }
    } else {
        for (built_in_descriptions) |entry| try result.append(allocator, entry);
    }
    return try result.toOwnedSlice(allocator);
}

fn showTypeDescriptions(snapshot: Snapshot) bool {
    const root = switch (snapshot.configuration) {
        .object => |object| object,
        else => return true,
    };
    const comments_value = root.get("comments") orelse return true;
    if (comments_value != .object) return true;
    const show = comments_value.object.get("showTypeDescriptions") orelse return true;
    return switch (show) {
        .bool => |value| value,
        else => true,
    };
}

fn configuredTypes(snapshot: Snapshot) ?[]const std.json.Value {
    const root = switch (snapshot.configuration) {
        .object => |object| object,
        else => return null,
    };
    const comments_value = root.get("comments") orelse return null;
    if (comments_value != .object) return null;
    const types = comments_value.object.get("types") orelse return null;
    return switch (types) {
        .array => |array| array.items,
        else => null,
    };
}

fn builtInDescription(name: []const u8) []const u8 {
    for (built_in_descriptions) |entry| {
        if (std.mem.eql(u8, entry.name, name)) return entry.description;
    }
    return "";
}

fn testSnapshot(allocator: Allocator, input: []const u8) !Snapshot {
    return .{
        .configuration = try std.json.parseFromSliceLeaky(std.json.Value, allocator, input, .{}),
        .diagnostic = null,
    };
}

test "comment descriptions default to the built-in types" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    const empty = try testSnapshot(allocator, "{}");
    const default_entries = try descriptions(allocator, empty);
    defer allocator.free(default_entries);
    try std.testing.expectEqual(@as(usize, 3), default_entries.len);
    for (built_in_descriptions, default_entries) |expected, actual| {
        try std.testing.expectEqualStrings(expected.name, actual.name);
        try std.testing.expectEqualStrings(expected.description, actual.description);
    }

    var invalid = empty;
    invalid.diagnostic = .{
        .code = .invalid_schema,
        .message = "invalid configuration",
        .path = "config.json",
    };
    const fallback = try descriptions(allocator, invalid);
    defer allocator.free(fallback);
    try std.testing.expectEqual(@as(usize, 3), fallback.len);
    for (built_in_descriptions, fallback) |expected, actual| {
        try std.testing.expectEqualStrings(expected.name, actual.name);
        try std.testing.expectEqualStrings(expected.description, actual.description);
    }
}

test "configured descriptions preserve order and use built-ins when omitted" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();
    const configured = try testSnapshot(allocator,
        \\{"comments":{"types":[
        \\  {"name":"CUSTOM","description":"Ask nicely"},
        \\  {"name":"ISSUE"},
        \\  {"name":"QUESTION","description":""}
        \\]}}
    );

    const configured_entries = try descriptions(allocator, configured);
    defer allocator.free(configured_entries);
    try std.testing.expectEqual(@as(usize, 3), configured_entries.len);
    try std.testing.expectEqualStrings("CUSTOM", configured_entries[0].name);
    try std.testing.expectEqualStrings("Ask nicely", configured_entries[0].description);
    try std.testing.expectEqualStrings("ISSUE", configured_entries[1].name);
    try std.testing.expectEqualStrings("Must fix", configured_entries[1].description);
    try std.testing.expectEqualStrings("QUESTION", configured_entries[2].name);
    try std.testing.expectEqualStrings("", configured_entries[2].description);
}

test "disabled or empty configured descriptions produce no legend" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    const disabled = try testSnapshot(allocator, "{\"comments\":{\"showTypeDescriptions\":false}}");
    const disabled_descriptions = try descriptions(allocator, disabled);
    defer allocator.free(disabled_descriptions);
    try std.testing.expectEqual(@as(usize, 0), disabled_descriptions.len);

    const no_types = try testSnapshot(allocator, "{\"comments\":{\"types\":[]}}");
    const no_descriptions = try descriptions(allocator, no_types);
    defer allocator.free(no_descriptions);
    try std.testing.expectEqual(@as(usize, 0), no_descriptions.len);
}

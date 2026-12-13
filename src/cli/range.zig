const std = @import("std");
const github_url = @import("github_url.zig");

/// Returns an owned BASE..HEAD for a compare URL, or null for a typed range.
pub fn normalize(allocator: std.mem.Allocator, value: []const u8) error{ InvalidGitHubUrl, OutOfMemory }!?[]u8 {
    const scheme, const rest = std.mem.cutScalar(u8, value, ':') orelse return null;
    if (!std.mem.startsWith(u8, rest, "//") and
        !(std.mem.startsWith(u8, rest, "/") and
            (std.ascii.eqlIgnoreCase(scheme, "https") or std.ascii.eqlIgnoreCase(scheme, "http")))) return null;

    const path = try github_url.repositoryPath(value);
    const prefix = "compare/";
    if (!std.mem.startsWith(u8, path, prefix)) return error.InvalidGitHubUrl;
    const comparison = path[prefix.len..];
    const base, const head = std.mem.cut(u8, comparison, "...") orelse
        std.mem.cut(u8, comparison, "..") orelse return error.InvalidGitHubUrl;
    if (base.len == 0 or head.len == 0) return error.InvalidGitHubUrl;

    var range: std.ArrayList(u8) = .empty;
    defer range.deinit(allocator);
    try appendEndpoint(allocator, &range, base);
    const base_end = range.items.len;
    try range.appendSlice(allocator, "..");
    const head_start = range.items.len;
    try appendEndpoint(allocator, &range, head);

    // A dot next to the separator would turn the result into a three-dot range.
    const decoded_base = range.items[0..base_end];
    const decoded_head = range.items[head_start..];
    if (std.mem.endsWith(u8, decoded_base, ".") or std.mem.startsWith(u8, decoded_head, "."))
        return error.InvalidGitHubUrl;
    return try range.toOwnedSlice(allocator);
}

fn appendEndpoint(allocator: std.mem.Allocator, range: *std.ArrayList(u8), encoded: []const u8) !void {
    const start = range.items.len;
    var offset: usize = 0;
    while (offset < encoded.len) {
        var byte = encoded[offset];
        offset += 1;
        if (byte == '%') {
            // A percent escape contains two hex digits, for example %2F for '/'.
            if (encoded.len - offset < 2) return error.InvalidGitHubUrl;
            const hex_digits = encoded[offset..][0..2];
            _ = std.fmt.hexToBytes(std.mem.asBytes(&byte), hex_digits) catch return error.InvalidGitHubUrl;
            offset += hex_digits.len;
        }
        if (std.ascii.isControl(byte)) return error.InvalidGitHubUrl;
        try range.append(allocator, byte);
    }
    if (std.mem.indexOf(u8, range.items[start..], "..") != null) return error.InvalidGitHubUrl;
}

test "compare URLs become typed ranges" {
    const allocator = std.testing.allocator;
    for ([_]struct { url: []const u8, range: []const u8 }{
        .{ .url = "https://github.com/HayesBarber/rvw/compare/v3.0.0...v3.1.0", .range = "v3.0.0..v3.1.0" },
        .{ .url = "https://github.com/owner/repo/compare/f75c570..3391dcc", .range = "f75c570..3391dcc" },
        .{ .url = "https://github.com/owner/repo/compare/0123456789abcdef0123456789abcdef01234567...abcdef0", .range = "0123456789abcdef0123456789abcdef01234567..abcdef0" },
        .{ .url = "HTTPS://GitHub.Com:443/owner/repo/compare/release/v1...feature%2Ftopic?expand=1#files", .range = "release/v1..feature/topic" },
        .{ .url = "https://github.com/owner/repo/compare/main%7E2...topic%252Fpart+name", .range = "main~2..topic%2Fpart+name" },
    }) |example| {
        const range = (try normalize(allocator, example.url)) orelse return error.ExpectedCompareUrl;
        defer allocator.free(range);
        try std.testing.expectEqualStrings(example.range, range);
    }
}

test "typed ranges bypass URL parsing" {
    const allocator = std.testing.allocator;
    try std.testing.expectEqual(null, try normalize(allocator, "main..HEAD"));
    try std.testing.expectEqual(null, try normalize(allocator, "main...HEAD"));
}

test "invalid compare URLs cannot produce a typed range" {
    for ([_][]const u8{
        "http://github.com/owner/repo/compare/base..head",
        "https:/github.com/owner/repo/compare/base..head",
        "https://github.com.example/owner/repo/compare/base..head",
        "https://github.com/owner/repo/pull/42",
        "https://github.com/owner/repo/compare",
        "https://github.com/owner/repo/compare/base...",
        "https://github.com/owner/repo/compare/...head",
        "https://github.com/owner/repo/compare/base....head",
        "https://github.com/owner/repo/compare/base...head..other",
        "https://github.com/owner/repo/compare/base...he%ad%",
        "https://github.com/owner/repo/compare/base...he%GGad",
        "https://github.com/owner/repo/compare/base...he%00ad",
        "https://github.com/owner/repo/compare/base...he%2e%2ead",
        "https://github.com/owner/repo/compare/base...%2ehead",
        "https://github.com/owner/repo/compare/base%2e...head",
    }) |value| {
        try std.testing.expectError(error.InvalidGitHubUrl, normalize(std.testing.allocator, value));
    }
}

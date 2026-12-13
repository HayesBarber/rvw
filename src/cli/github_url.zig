const std = @import("std");

pub fn repositoryPath(value: []const u8) error{InvalidGitHubUrl}![]const u8 {
    const scheme, const rest = std.mem.cut(u8, value, "://") orelse return error.InvalidGitHubUrl;
    if (!std.ascii.eqlIgnoreCase(scheme, "https")) return error.InvalidGitHubUrl;
    const authority, const path = std.mem.cutScalar(u8, rest, '/') orelse return error.InvalidGitHubUrl;
    if (!std.ascii.eqlIgnoreCase(authority, "github.com") and
        !std.ascii.eqlIgnoreCase(authority, "github.com:443")) return error.InvalidGitHubUrl;
    for (path) |byte| {
        if (std.ascii.isWhitespace(byte) or std.ascii.isControl(byte)) return error.InvalidGitHubUrl;
    }

    const path_end = std.mem.findAny(u8, path, "?#") orelse path.len;
    const owner, const repository_path = std.mem.cutScalar(u8, path[0..path_end], '/') orelse
        return error.InvalidGitHubUrl;
    const repository, const route_path = std.mem.cutScalar(u8, repository_path, '/') orelse
        return error.InvalidGitHubUrl;
    if (!validRepositoryPart(owner) or !validRepositoryPart(repository)) return error.InvalidGitHubUrl;
    return route_path;
}

fn validRepositoryPart(part: []const u8) bool {
    if (part.len == 0 or std.mem.eql(u8, part, ".") or std.mem.eql(u8, part, "..")) return false;
    for (part) |byte| {
        if (!std.ascii.isAlphanumeric(byte) and byte != '-' and byte != '_' and byte != '.') return false;
    }
    return true;
}

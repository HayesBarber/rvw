const std = @import("std");

pub fn compactRevision(revision: []const u8) []const u8 {
    if (revision.len < 40 or revision.len > 64) return revision;
    for (revision) |character| {
        if (!std.ascii.isHex(character) or std.ascii.isUpper(character)) return revision;
    }
    return revision[0..7];
}

const std = @import("std");

pub fn utf16Offset(text: []const u8, offset: usize) !usize {
    const view = std.unicode.Utf8View.init(text[0..offset]) catch return error.SearchFailed;
    var iterator = view.iterator();
    var count: usize = 0;
    while (iterator.nextCodepoint()) |codepoint| count += if (codepoint > 0xffff) @as(usize, 2) else 1;
    return count;
}

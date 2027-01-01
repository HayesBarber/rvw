const std = @import("std");
const root = @import("cli/root.zig");

pub fn main(init: std.process.Init) u8 {
    return root.run(init);
}

test {
    _ = @import("cli/launch.zig");
    _ = @import("cli/launch_summary.zig");
    _ = @import("cli/pr.zig");
    _ = @import("cli/range.zig");
}

pub const model = @import("app/model.zig");
pub const config = @import("config/config.zig");
pub const provider = @import("provider/provider.zig");
pub const dispatcher = @import("app/dispatcher.zig");
pub const core = @import("app/core.zig");
pub const session = @import("app/session.zig");
pub const session_owner = @import("app/session_owner.zig");
pub const startup = @import("app/startup.zig");
pub const json_protocol = @import("app/json_protocol.zig");
pub const http = @import("transport/http.zig");
pub const unix_socket = @import("transport/unix_socket.zig");
pub const repository = @import("util/repository.zig");
pub const output = @import("output/output.zig");
pub const log = @import("log/log.zig");
pub const util = struct {
    pub const pull_request = @import("util/pull_request.zig");
};

test {
    _ = @import("transport/http.zig");
    _ = @import("config/config.zig");
    _ = @import("app/startup.zig");
    _ = @import("app/core.zig");
    _ = @import("app/session.zig");
    _ = @import("app/session_owner.zig");
    _ = @import("app/json_protocol.zig");
    _ = @import("provider/text_search/commit.zig");
    _ = @import("provider/text_search/file.zig");
    _ = @import("provider/text_search/ripgrep.zig");
    _ = @import("provider/comment/memory.zig");
    _ = @import("provider/repository/interface.zig");
    _ = @import("provider/pull_request/interface.zig");
    _ = @import("provider/pull_request/github_cli.zig");
    _ = @import("provider/repository/git.zig");
    _ = @import("provider/diff/git.zig");
    _ = @import("provider/file/filesystem.zig");
    _ = @import("provider/filetree/walk.zig");
    _ = @import("provider/filetree/gitignore.zig");
    _ = @import("util/git_process.zig");
    _ = util.pull_request;
}

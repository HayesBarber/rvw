const std = @import("std");
const dispatcher_module = @import("dispatcher.zig");
const model = @import("model.zig");
const log = @import("../log/interface.zig");

const Allocator = std.mem.Allocator;

pub fn encodeResponse(allocator: Allocator, response: model.Response) ![]u8 {
    return switch (response) {
        inline else => |value| std.json.Stringify.valueAlloc(allocator, value, .{}),
    };
}

pub fn encodeError(allocator: Allocator, code: model.ErrorCode) ![]u8 {
    return std.json.Stringify.valueAlloc(allocator, .{
        .@"error" = .{ .code = code, .message = model.errorMessage(code) },
    }, .{});
}

pub fn dispatchJson(allocator: Allocator, dispatcher: dispatcher_module.Dispatcher, input: []const u8) ![]u8 {
    var parsed = std.json.parseFromSlice(std.json.Value, allocator, input, .{}) catch {
        return encodeEnvelopeError(allocator, .malformed_request);
    };
    defer parsed.deinit();

    const request = decodeRequestValue(allocator, parsed.value) catch |err| return encodeEnvelopeError(
        allocator,
        if (err == error.UnknownOperation) .unknown_operation else .malformed_request,
    );

    const session_id = decodeSessionId(parsed.value) catch return encodeEnvelopeError(allocator, .malformed_request);
    const scoped = dispatcher.dispatchScoped(request, session_id) catch |err| {
        return encodeEnvelopeError(allocator, model.errorCode(err));
    };
    defer scoped.deinit();
    const encoded = try switch (scoped.response) {
        inline else => |data| std.json.Stringify.valueAlloc(allocator, .{ .ok = true, .data = data }, .{}),
    };
    return encoded;
}

pub fn decodeSessionId(value: std.json.Value) error{MalformedRequest}!?u64 {
    const object = switch (value) {
        .object => |object| object,
        else => return error.MalformedRequest,
    };
    const id = object.get("sessionId") orelse return null;
    if (id != .integer or id.integer <= 0 or id.integer > model.maximum_session_id) return error.MalformedRequest;
    return @intCast(id.integer);
}

pub fn parseSessionId(value: []const u8) error{MalformedRequest}!u64 {
    if (value.len == 0) return error.MalformedRequest;
    for (value) |byte| if (!std.ascii.isDigit(byte)) return error.MalformedRequest;
    const id = std.fmt.parseInt(u64, value, 10) catch return error.MalformedRequest;
    if (id == 0 or id > model.maximum_session_id) return error.MalformedRequest;
    return id;
}

fn decodeReviewSource(value: std.json.Value) error{MalformedRequest}!model.DiffSource {
    const object = switch (value) {
        .object => |object| object,
        else => return error.MalformedRequest,
    };
    const kind = jsonString(object.get("kind")) orelse return error.MalformedRequest;
    if (std.mem.eql(u8, kind, "commit-range")) {
        if (object.count() != 3) return error.MalformedRequest;
        return .{ .commit_range = .{
            .base = try decodeRevision(object.get("base")),
            .head = try decodeRevision(object.get("head")),
        } };
    }
    if (std.mem.eql(u8, kind, "working-tree")) {
        if (object.count() != 2) return error.MalformedRequest;
        return .{ .working_tree = .{ .base = try decodeRevision(object.get("base")) } };
    }
    if (std.mem.eql(u8, kind, "pull-request")) {
        if (object.count() != 2) return error.MalformedRequest;
        const number = object.get("number") orelse return error.MalformedRequest;
        if (number != .integer or number.integer <= 0 or number.integer > std.math.maxInt(u32)) return error.MalformedRequest;
        return .{ .pull_request = .{ .number = @intCast(number.integer) } };
    }
    return error.MalformedRequest;
}

fn decodeRevision(value: ?std.json.Value) error{MalformedRequest}![]const u8 {
    const revision = jsonString(value) orelse return error.MalformedRequest;
    if (revision.len == 0 or std.mem.indexOfScalar(u8, revision, 0) != null) return error.MalformedRequest;
    return revision;
}

pub const DecodeError = error{ MalformedRequest, UnknownOperation, OutOfMemory };

pub fn decodeRequestValue(allocator: Allocator, value: std.json.Value) DecodeError!model.Request {
    const object = switch (value) {
        .object => |object| object,
        else => return error.MalformedRequest,
    };
    const operation = jsonString(object.get("type")) orelse return error.MalformedRequest;

    if (std.mem.eql(u8, operation, "log")) return decodeLog(value);
    if (std.mem.eql(u8, operation, "get_configuration")) return .get_configuration;
    if (std.mem.eql(u8, operation, "get_launch_intent")) return .get_launch_intent;
    if (std.mem.eql(u8, operation, "acknowledge_launch_intent")) return .acknowledge_launch_intent;
    if (std.mem.eql(u8, operation, "get_review_session")) return .get_review_session;
    if (std.mem.eql(u8, operation, "reload_review")) return .{ .reload_review = .{
        .source = if (object.get("source")) |source| try decodeReviewSource(source) else null,
    } };
    if (std.mem.eql(u8, operation, "get_diff_overview")) return .get_diff_overview;
    if (std.mem.eql(u8, operation, "list_commits")) return .list_commits;
    if (std.mem.eql(u8, operation, "list_working_tree_changes")) return .list_working_tree_changes;
    if (std.mem.eql(u8, operation, "list_open_pull_requests")) return .list_open_pull_requests;
    if (std.mem.eql(u8, operation, "get_files")) return .get_files;
    if (std.mem.eql(u8, operation, "get_files_not_ignored")) return .get_files_not_ignored;
    if (std.mem.eql(u8, operation, "search_text")) {
        const query = jsonString(object.get("query")) orelse return error.MalformedRequest;
        const mode_value = jsonString(object.get("mode")) orelse return error.MalformedRequest;
        const mode = std.meta.stringToEnum(model.TextSearchMode, mode_value) orelse return error.MalformedRequest;
        return .{ .search_text = .{ .query = query, .mode = mode } };
    }
    if (std.mem.eql(u8, operation, "search_file_text")) {
        const query = jsonString(object.get("query")) orelse return error.MalformedRequest;
        const id = object.get("snapshotId") orelse return error.MalformedRequest;
        if (id != .integer or id.integer <= 0 or id.integer > model.maximum_snapshot_id) return error.MalformedRequest;
        return .{ .search_file_text = .{ .query = query, .snapshot_id = @intCast(id.integer) } };
    }
    if (std.mem.eql(u8, operation, "get_file")) {
        const path = jsonString(object.get("path")) orelse return error.MalformedRequest;
        if (path.len == 0) return error.MalformedRequest;
        return .{ .get_file = .{ .path = path } };
    }
    if (std.mem.eql(u8, operation, "get_file_diff")) {
        const diff_id = jsonString(object.get("diffId")) orelse return error.MalformedRequest;
        const path = jsonString(object.get("path")) orelse return error.MalformedRequest;
        return .{ .get_file_diff = .{ .diff_id = diff_id, .path = path } };
    }
    if (std.mem.eql(u8, operation, "get_comments")) return .get_comments;
    if (std.mem.eql(u8, operation, "copy_comments_as_markdown")) return .{ .copy_comments_as_markdown = .{
        .file_order = try optionalStringArray(allocator, object.get("fileOrder")),
    } };
    if (std.mem.eql(u8, operation, "copy_file_path")) {
        const path = jsonString(object.get("path")) orelse return error.MalformedRequest;
        const format_value = jsonString(object.get("format")) orelse return error.MalformedRequest;
        const format: model.FilePathFormat = if (std.mem.eql(u8, format_value, "relative"))
            .relative
        else if (std.mem.eql(u8, format_value, "absolute"))
            .absolute
        else
            return error.MalformedRequest;
        return .{ .copy_file_path = .{ .path = path, .format = format } };
    }
    if (std.mem.eql(u8, operation, "create_comment")) {
        const body = jsonString(object.get("body")) orelse return error.MalformedRequest;
        const comment_type = try optionalJsonString(object.get("commentType"));
        const target = parseCommentTarget(object.get("target")) orelse return error.MalformedRequest;
        return .{ .create_comment = .{ .body = body, .comment_type = comment_type, .target = target } };
    }
    if (std.mem.eql(u8, operation, "edit_comment")) {
        const comment_id = jsonString(object.get("commentId")) orelse return error.MalformedRequest;
        const body = jsonString(object.get("body")) orelse return error.MalformedRequest;
        const comment_type = try optionalJsonString(object.get("commentType"));
        return .{ .edit_comment = .{ .comment_id = comment_id, .body = body, .comment_type = comment_type } };
    }
    if (std.mem.eql(u8, operation, "delete_comment")) {
        const comment_id = jsonString(object.get("commentId")) orelse return error.MalformedRequest;
        return .{ .delete_comment = .{ .comment_id = comment_id } };
    }
    if (std.mem.eql(u8, operation, "clear_comments")) return .clear_comments;
    return error.UnknownOperation;
}

fn jsonString(value: ?std.json.Value) ?[]const u8 {
    return switch (value orelse return null) {
        .string => |string| string,
        else => null,
    };
}

fn optionalJsonString(value: ?std.json.Value) DecodeError!?[]const u8 {
    return switch (value orelse return null) {
        .null => null,
        .string => |string| string,
        else => error.MalformedRequest,
    };
}

fn optionalStringArray(allocator: Allocator, value: ?std.json.Value) DecodeError![]const []const u8 {
    const array = switch (value orelse return &.{}) {
        .null => return &.{},
        .array => |array| array,
        else => return error.MalformedRequest,
    };
    const items = try allocator.alloc([]const u8, array.items.len);
    for (array.items, 0..) |item, index| {
        items[index] = switch (item) {
            .string => |string| string,
            else => return error.MalformedRequest,
        };
    }
    return items;
}

fn jsonUnsigned(value: ?std.json.Value) ?usize {
    return switch (value orelse return null) {
        .integer => |integer| if (integer >= 0) @intCast(integer) else null,
        else => null,
    };
}

fn parseCommentTarget(value: ?std.json.Value) ?model.CommentTarget {
    const object = switch (value orelse return null) {
        .object => |object| object,
        else => return null,
    };
    const kind = jsonString(object.get("kind")) orelse return null;
    if (std.mem.eql(u8, kind, "review")) {
        for ([_][]const u8{ "path", "side", "startLine", "endLine" }) |field| {
            if (object.contains(field)) return null;
        }
        return .review;
    }
    const path = jsonString(object.get("path")) orelse return null;
    if (std.mem.eql(u8, kind, "file")) return .{ .file = .{ .path = path } };
    if (!std.mem.eql(u8, kind, "line")) return null;

    const side_value = jsonString(object.get("side")) orelse return null;
    const start_line = jsonUnsigned(object.get("startLine")) orelse return null;
    const end_line = jsonUnsigned(object.get("endLine")) orelse return null;
    if (std.mem.eql(u8, side_value, "old")) return .{ .line = .{
        .path = path,
        .side = .old,
        .startLine = start_line,
        .endLine = end_line,
    } };
    if (std.mem.eql(u8, side_value, "new")) return .{ .line = .{
        .path = path,
        .side = .new,
        .startLine = start_line,
        .endLine = end_line,
    } };
    return null;
}

fn encodeEnvelopeError(allocator: Allocator, code: model.ErrorCode) ![]u8 {
    return std.json.Stringify.valueAlloc(allocator, .{
        .ok = false,
        .@"error" = .{ .code = code, .message = model.errorMessage(code) },
    }, .{});
}

test "comment mutation requests decode optional types" {
    var parsed_edit = try std.json.parseFromSlice(
        std.json.Value,
        std.testing.allocator,
        "{\"type\":\"edit_comment\",\"commentId\":\"comment-7\",\"body\":\"revised\",\"commentType\":\"QUESTION\"}",
        .{},
    );
    defer parsed_edit.deinit();
    const edit = try decodeRequestValue(std.testing.allocator, parsed_edit.value);
    try std.testing.expectEqualStrings("comment-7", edit.edit_comment.comment_id);
    try std.testing.expectEqualStrings("revised", edit.edit_comment.body);
    try std.testing.expectEqualStrings("QUESTION", edit.edit_comment.comment_type.?);

    var parsed_delete = try std.json.parseFromSlice(
        std.json.Value,
        std.testing.allocator,
        "{\"type\":\"delete_comment\",\"commentId\":\"comment-7\"}",
        .{},
    );
    defer parsed_delete.deinit();
    const delete = try decodeRequestValue(std.testing.allocator, parsed_delete.value);
    try std.testing.expectEqualStrings("comment-7", delete.delete_comment.comment_id);

    var parsed_clear = try std.json.parseFromSlice(
        std.json.Value,
        std.testing.allocator,
        "{\"type\":\"clear_comments\"}",
        .{},
    );
    defer parsed_clear.deinit();
    const clear = try decodeRequestValue(std.testing.allocator, parsed_clear.value);
    try std.testing.expectEqual(model.Request.clear_comments, clear);
}

test "reload review request decodes" {
    var parsed = try std.json.parseFromSlice(
        std.json.Value,
        std.testing.allocator,
        "{\"type\":\"reload_review\"}",
        .{},
    );
    defer parsed.deinit();
    try std.testing.expect((try decodeRequestValue(std.testing.allocator, parsed.value)).reload_review.source == null);
}

test "file path copy requests require a supported format" {
    var parsed_relative = try std.json.parseFromSlice(
        std.json.Value,
        std.testing.allocator,
        "{\"type\":\"copy_file_path\",\"path\":\"nested/renamed ü.txt\",\"format\":\"relative\"}",
        .{},
    );
    defer parsed_relative.deinit();
    const relative = try decodeRequestValue(std.testing.allocator, parsed_relative.value);
    try std.testing.expectEqualStrings("nested/renamed ü.txt", relative.copy_file_path.path);
    try std.testing.expectEqual(model.FilePathFormat.relative, relative.copy_file_path.format);

    var parsed_invalid = try std.json.parseFromSlice(
        std.json.Value,
        std.testing.allocator,
        "{\"type\":\"copy_file_path\",\"path\":\"README.md\",\"format\":\"markdown\"}",
        .{},
    );
    defer parsed_invalid.deinit();
    try std.testing.expectError(error.MalformedRequest, decodeRequestValue(std.testing.allocator, parsed_invalid.value));
}

fn decodeLog(value: std.json.Value) DecodeError!model.Request {
    const object = value.object;
    const level = log.Level.parse(jsonString(object.get("level")) orelse return error.MalformedRequest) orelse return error.MalformedRequest;
    const message = jsonString(object.get("message")) orelse return error.MalformedRequest;
    if (std.mem.trim(u8, message, &std.ascii.whitespace).len == 0) return error.MalformedRequest;
    var trace: ?[]const u8 = null;
    if (object.get("traceId")) |field| {
        if (field != .null) {
            trace = jsonString(field) orelse return error.MalformedRequest;
            if (trace.?.len == 0) return error.MalformedRequest;
        }
    }
    var context: ?std.json.Value = null;
    if (object.get("context")) |field| {
        if (field != .null) {
            if (field != .object) return error.MalformedRequest;
            context = field;
        }
    }
    return .{ .log = .{ .level = level, .source = .frontend, .message = message, .context = context, .traceId = trace } };
}

test "log relay validates fields and preserves context and trace" {
    const input =
        \\{"type":"log","level":"warn","message":"frontend error","traceId":"op-7","source":"backend","timestamp":1,"context":{"nested":{"count":2,"ok":true},"array":[null,3]}}
    ;
    var parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, input, .{});
    defer parsed.deinit();
    const event = (try decodeRequestValue(std.testing.allocator, parsed.value)).log;
    try std.testing.expectEqual(log.Source.frontend, event.source);
    const encoded = try log.encodeEvent(std.testing.allocator, std.testing.io, event);
    defer std.testing.allocator.free(encoded);
    var retained = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, encoded, .{});
    defer retained.deinit();
    try std.testing.expectEqualStrings("warning", retained.value.object.get("level").?.string);
    try std.testing.expectEqualStrings("op-7", retained.value.object.get("traceId").?.string);
    try std.testing.expect(retained.value.object.get("timestamp").?.integer != 1);
    try std.testing.expectEqual(@as(i64, 2), retained.value.object.get("context").?.object.get("nested").?.object.get("count").?.integer);
    for ([_][]const u8{
        "{}",                                                                        "{\"type\":\"log\",\"message\":\"x\"}",
        "{\"type\":\"log\",\"level\":\"ERROR\",\"message\":\"x\"}",                  "{\"type\":\"log\",\"level\":\"error\",\"message\":\" \"}",
        "{\"type\":\"log\",\"level\":\"error\",\"message\":\"x\",\"traceId\":\"\"}", "{\"type\":\"log\",\"level\":\"error\",\"message\":\"x\",\"context\":[]}",
    }) |invalid| {
        var bad = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, invalid, .{});
        defer bad.deinit();
        try std.testing.expectError(error.MalformedRequest, decodeRequestValue(std.testing.allocator, bad.value));
    }
}

test "null relay options are omitted" {
    var parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator,
        \\{"type":"log","level":"err","message":"event","context":null,"traceId":null}
    , .{});
    defer parsed.deinit();
    const event = (try decodeRequestValue(std.testing.allocator, parsed.value)).log;
    try std.testing.expect(event.context == null);
    try std.testing.expect(event.traceId == null);
}

test "text search parses both modes and requires query and mode strings" {
    for (std.enums.values(model.TextSearchMode)) |mode| {
        const input = try std.json.Stringify.valueAlloc(std.testing.allocator, .{ .type = "search_text", .query = "雪😀", .mode = mode }, .{});
        defer std.testing.allocator.free(input);
        var parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, input, .{});
        defer parsed.deinit();
        const request = (try decodeRequestValue(std.testing.allocator, parsed.value)).search_text;
        try std.testing.expectEqual(mode, request.mode);
        try std.testing.expectEqualStrings("雪😀", request.query);
    }
    for ([_][]const u8{
        \\{"type":"search_text","mode":"ignore-aware"}
        ,
        \\{"type":"search_text","query":"x"}
        ,
        \\{"type":"search_text","query":null,"mode":"all-files"}
        ,
        \\{"type":"search_text","query":"x","mode":"unknown"}
        ,
        \\{"type":"search_text","query":"x","mode":false}
        ,
    }) |input| {
        var parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, input, .{});
        defer parsed.deinit();
        try std.testing.expectError(error.MalformedRequest, decodeRequestValue(std.testing.allocator, parsed.value));
    }
}

test "text search serializes navigation metadata UTF-16 spans and truncation" {
    const response: model.Response = .{ .text_search = .{
        .matches = &.{.{ .path = "src/雪.txt", .lineNumber = 12, .lineText = "a😀é", .spans = &.{.{ .start = 1, .end = 3 }}, .side = .old }},
        .truncated = true,
    } };
    const encoded = try encodeResponse(std.testing.allocator, response);
    defer std.testing.allocator.free(encoded);
    try std.testing.expectEqualStrings(
        \\{"matches":[{"path":"src/雪.txt","lineNumber":12,"lineText":"a😀é","spans":[{"start":1,"end":3}],"side":"old"}],"truncated":true}
    , encoded);
}

test "review comment targets decode and encode without location fields" {
    var parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator,
        \\{"type":"create_comment","body":"Summary","commentType":"QUESTION","target":{"kind":"review"}}
    , .{});
    defer parsed.deinit();
    const request = try decodeRequestValue(std.testing.allocator, parsed.value);
    try std.testing.expect(request.create_comment.target == .review);
    try std.testing.expectEqualStrings("QUESTION", request.create_comment.comment_type.?);
    const encoded = try encodeResponse(std.testing.allocator, .{ .comment = .{
        .id = "comment-1",
        .body = request.create_comment.body,
        .commentType = request.create_comment.comment_type,
        .target = request.create_comment.target,
    } });
    defer std.testing.allocator.free(encoded);
    try std.testing.expectEqualStrings(
        \\{"id":"comment-1","body":"Summary","commentType":"QUESTION","target":{"kind":"review"}}
    , encoded);
}

test "review comment requests reject location fields and still require a target" {
    const inputs = [_][]const u8{
        \\{"type":"create_comment","body":"Summary"}
        ,
        \\{"type":"create_comment","body":"Summary","target":{"kind":"review","path":"a.txt"}}
        ,
        \\{"type":"create_comment","body":"Summary","target":{"kind":"review","side":"new"}}
        ,
        \\{"type":"create_comment","body":"Summary","target":{"kind":"review","startLine":1}}
        ,
        \\{"type":"create_comment","body":"Summary","target":{"kind":"review","endLine":1}}
        ,
    };
    for (inputs) |input| {
        var parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, input, .{});
        defer parsed.deinit();
        try std.testing.expectError(error.MalformedRequest, decodeRequestValue(std.testing.allocator, parsed.value));
    }
}

test "native repository responses release result storage when serialization fails" {
    const Test = struct {
        fn dispatch(_: *anyopaque, request: model.Request) !model.Response {
            var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
            errdefer arena.deinit();
            return switch (request) {
                .list_commits => blk: {
                    const commits = try arena.allocator().alloc(model.Commit, 1);
                    commits[0] = .{
                        .sha = "0123456789abcdef0123456789abcdef01234567",
                        .subject = "Commit subject",
                        .authorName = "Author",
                        .commitDate = "2026-10-27T18:00:00Z",
                    };
                    break :blk .{ .commit_list = .{ .commits = commits, .arena = arena } };
                },
                .list_open_pull_requests => blk: {
                    const requests = try arena.allocator().alloc(model.PullRequest, 1);
                    requests[0] = .{
                        .number = 42,
                        .title = "Draft PR",
                        .authorLogin = "author",
                        .url = "https://github.com/owner/repo/pull/42",
                        .isDraft = true,
                        .baseRefName = "main",
                        .headRefName = "feature",
                    };
                    break :blk .{ .pull_request_list = .{ .pullRequests = requests, .arena = arena } };
                },
                .list_working_tree_changes => blk: {
                    const files = try arena.allocator().alloc(model.FileSummary, 1);
                    files[0] = .{ .path = "file.txt", .status = .modified, .additions = 1, .deletions = 0 };
                    break :blk .{ .working_tree_changes = .{ .files = files, .arena = arena } };
                },
                else => error.UnexpectedRequest,
            };
        }
        fn run(allocator: Allocator, input: []const u8) !void {
            var context: u8 = 0;
            const encoded = try dispatchJson(allocator, .{ .context = &context, .dispatchFn = dispatch }, input);
            defer allocator.free(encoded);
        }
    };
    for ([_][]const u8{
        "{\"type\":\"list_commits\"}",
        "{\"type\":\"list_open_pull_requests\"}",
        "{\"type\":\"list_working_tree_changes\"}",
    }) |input| {
        try std.testing.checkAllAllocationFailures(std.testing.allocator, Test.run, .{input});
    }
}

test "session IDs use positive safe integers and reject malformed payloads" {
    for ([_][]const u8{ "0", "-1", "1.5", "null", "true", "\"1\"", "9007199254740992" }) |value| {
        const input = try std.fmt.allocPrint(std.testing.allocator, "{{\"sessionId\":{s}}}", .{value});
        defer std.testing.allocator.free(input);
        var parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, input, .{});
        defer parsed.deinit();
        try std.testing.expectError(error.MalformedRequest, decodeSessionId(parsed.value));
    }
    for ([_][]const u8{ "", "0", "-1", "+1", "1.5", " 1", "9007199254740992" }) |value| {
        try std.testing.expectError(error.MalformedRequest, parseSessionId(value));
    }
    try std.testing.expectEqual(@as(u64, 1), try parseSessionId("1"));
    try std.testing.expectEqual(model.maximum_session_id, try parseSessionId("9007199254740991"));
}

test "reload sources preserve full commit IDs and keep the working tree explicit" {
    const base = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
    const head = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb";
    for ([_]model.DiffSource{
        .{ .commit_range = .{ .base = base, .head = head } },
        .{ .working_tree = .{ .base = base } },
        .{ .pull_request = .{ .number = 123 } },
    }) |source| {
        const input = try std.json.Stringify.valueAlloc(std.testing.allocator, .{ .type = "reload_review", .source = source }, .{});
        defer std.testing.allocator.free(input);
        var parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, input, .{});
        defer parsed.deinit();
        const decoded = (try decodeRequestValue(std.testing.allocator, parsed.value)).reload_review.source.?;
        try std.testing.expectEqualDeep(source, decoded);
    }
    for ([_][]const u8{
        "null", "[]", "{}",
        \\{"kind":"unknown"}
        ,
        \\{"kind":"commit-range","base":"a"}
        ,
        \\{"kind":"commit-range","base":"","head":"b"}
        ,
        \\{"kind":"commit-range","base":"a","head":2}
        ,
        \\{"kind":"working-tree"}
        ,
        \\{"kind":"working-tree","base":"a","head":"fake"}
        ,
        \\{"kind":"working-tree","base":"a\u0000b"}
        ,
        \\{"kind":"pull-request","number":0}
        ,
        \\{"kind":"pull-request","number":-1}
        ,
        \\{"kind":"pull-request","number":1.5}
        ,
        \\{"kind":"pull-request","number":4294967296}
        ,
        \\{"kind":"pull-request","number":"123"}
        ,
        \\{"kind":"pull-request","number":123,"base":"stale"}
        ,
    }) |source| {
        const input = try std.fmt.allocPrint(std.testing.allocator, "{{\"type\":\"reload_review\",\"source\":{s}}}", .{source});
        defer std.testing.allocator.free(input);
        var parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, input, .{});
        defer parsed.deinit();
        try std.testing.expectError(error.MalformedRequest, decodeRequestValue(std.testing.allocator, parsed.value));
    }
}

const std = @import("std");
const config = @import("interface.zig");

const Allocator = std.mem.Allocator;
const Io = std.Io;

const maximum_configuration_size = 1024 * 1024;
const relative_configuration_path = ".config/rvw/config.json";
const default_comment_types = [_][]const u8{ "ISSUE", "QUESTION", "NITPICK" };
const comment_fields = [_][]const u8{ "types", "defaultType", "intro", "outro", "showTypeDescriptions" };
const comment_type_fields = [_][]const u8{ "name", "description" };

pub const Environment = struct {
    home: ?[]const u8 = null,
};

/// Owns the user configuration loaded once for an application process. Invalid
/// input is represented by an empty configuration and a diagnostic rather than
/// an initialization error.
pub const Loaded = struct {
    arena: std.heap.ArenaAllocator,
    snapshot: config.Snapshot,

    pub fn deinit(self: *Loaded) void {
        self.arena.deinit();
        self.* = undefined;
    }
};

pub fn load(backing_allocator: Allocator, io: Io, environment: Environment) Allocator.Error!Loaded {
    var arena = std.heap.ArenaAllocator.init(backing_allocator);
    errdefer arena.deinit();
    const allocator = arena.allocator();

    const path = resolvePath(allocator, environment.home) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
    } orelse {
        return .{
            .arena = arena,
            .snapshot = diagnosticSnapshot(
                .file_read_failure,
                "unable to resolve user configuration because HOME is not set",
                "~/.config/rvw/config.json",
            ),
        };
    };

    const input = Io.Dir.cwd().readFileAlloc(
        io,
        path,
        allocator,
        .limited(maximum_configuration_size),
    ) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.FileNotFound => return .{
            .arena = arena,
            .snapshot = emptySnapshot(),
        },
        else => return .{
            .arena = arena,
            .snapshot = diagnosticSnapshot(
                .file_read_failure,
                try std.fmt.allocPrint(
                    allocator,
                    "unable to read user configuration: {s}",
                    .{@errorName(err)},
                ),
                path,
            ),
        },
    };

    const parsed = try parseConfiguration(allocator, input);
    const snapshot = switch (parsed) {
        .configuration => |configuration| config.Snapshot{
            .configuration = configuration,
            .diagnostic = null,
        },
        .malformed_json => diagnosticSnapshot(
            .malformed_json,
            "user configuration contains malformed JSON",
            path,
        ),
        .invalid_schema => |schema_error| diagnosticSnapshot(
            .invalid_schema,
            schemaErrorMessage(schema_error),
            path,
        ),
    };
    return .{ .arena = arena, .snapshot = snapshot };
}

pub fn resolvePath(allocator: Allocator, home: ?[]const u8) Allocator.Error!?[]u8 {
    const directory = home orelse return null;
    return try std.fs.path.join(allocator, &.{ directory, relative_configuration_path });
}

const ParseResult = union(enum) {
    configuration: std.json.Value,
    malformed_json,
    invalid_schema: SchemaError,
};

const SchemaError = error{
    executables_not_object,
    unknown_executables_field,
    invalid_executable_path,
    invalid_command_line,
    invalid_alias_name,
    alias_shadows_action,
    unknown_alias_target,
    duplicate_field,
    root_not_object,
    unknown_root_field,
    keybindings_not_object,
    unknown_keybindings_field,
    normal_not_object,
    leader_not_string,
    empty_leader,
    invalid_utf8_leader,
    empty_action,
    sequences_not_array,
    sequence_not_array,
    empty_sequence,
    key_not_string,
    empty_key,
    invalid_utf8_key,
    diff_not_object,
    unknown_diff_field,
    wrap_lines_not_boolean,
    relative_line_numbers_not_boolean,
    comments_not_object,
    unknown_comments_field,
    comment_types_not_array,
    comment_type_not_object,
    comment_type_name_not_string,
    unknown_comment_type_field,
    comment_type_description_not_string,
    blank_comment_type,
    multiline_comment_type,
    duplicate_comment_type,
    default_comment_type_not_string_or_null,
    default_comment_type_not_configured,
    comment_intro_not_string,
    comment_outro_not_string,
    show_type_descriptions_not_boolean,
};

fn parseConfiguration(allocator: Allocator, input: []const u8) Allocator.Error!ParseResult {
    const value = std.json.parseFromSliceLeaky(std.json.Value, allocator, input, .{
        .allocate = .alloc_always,
    }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.DuplicateField => return .{ .invalid_schema = error.duplicate_field },
        else => return .malformed_json,
    };
    const catalog = std.json.parseFromSliceLeaky(std.json.Value, allocator, @embedFile("../app/application-actions.json"), .{}) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => unreachable,
    };
    validateConfiguration(value, catalog) catch |err| return .{ .invalid_schema = err };
    return .{ .configuration = value };
}

fn validateConfiguration(value: std.json.Value, catalog: std.json.Value) SchemaError!void {
    const root = switch (value) {
        .object => |object| object,
        else => return error.root_not_object,
    };
    if (!onlyFields(root, &.{ "keybindings", "diff", "comments", "commandLine", "executables" })) return error.unknown_root_field;

    if (root.get("executables")) |executables| {
        if (executables != .object) return error.executables_not_object;
        if (!onlyFields(executables.object, &.{ "git", "gh", "rg" })) return error.unknown_executables_field;
        var paths = executables.object.iterator();
        while (paths.next()) |entry| {
            const path = entry.value_ptr.*;
            if (path != .string or path.string.len == 0 or
                !std.fs.path.isAbsolute(path.string) or std.mem.indexOfScalar(u8, path.string, 0) != null)
                return error.invalid_executable_path;
        }
    }

    if (root.get("commandLine")) |command_line| {
        if (command_line != .object or !onlyFields(command_line.object, &.{"aliases"})) return error.invalid_command_line;
        if (command_line.object.get("aliases")) |aliases| {
            if (aliases != .object) return error.invalid_command_line;
            var entries = aliases.object.iterator();
            while (entries.next()) |entry| {
                const name = entry.key_ptr.*;
                if (name.len == 0 or containsWhitespace(name)) return error.invalid_alias_name;
                if (isApplicationAction(catalog, name)) return error.alias_shadows_action;
                const target = entry.value_ptr.*;
                if (target != .string or !isApplicationAction(catalog, target.string)) return error.unknown_alias_target;
            }
        }
    }

    if (root.get("comments")) |comments_value| {
        const comments = switch (comments_value) {
            .object => |object| object,
            else => return error.comments_not_object,
        };
        if (!onlyFields(comments, &comment_fields)) return error.unknown_comments_field;
        if (comments.get("intro")) |intro| {
            if (intro != .string) return error.comment_intro_not_string;
        }
        if (comments.get("outro")) |outro| {
            if (outro != .string) return error.comment_outro_not_string;
        }
        if (comments.get("showTypeDescriptions")) |show_descriptions| {
            if (show_descriptions != .bool) return error.show_type_descriptions_not_boolean;
        }

        const types = if (comments.get("types")) |types_value| switch (types_value) {
            .array => |array| array.items,
            else => return error.comment_types_not_array,
        } else null;
        if (types) |configured_types| {
            for (configured_types, 0..) |type_value, index| {
                const name = try configuredCommentTypeName(type_value);
                for (configured_types[0..index]) |previous| {
                    if (std.mem.eql(u8, try configuredCommentTypeName(previous), name)) return error.duplicate_comment_type;
                }
            }
        }

        if (comments.get("defaultType")) |default_value| {
            const default_type = switch (default_value) {
                .null => null,
                .string => |string| string,
                else => return error.default_comment_type_not_string_or_null,
            };
            if (default_type) |name| {
                if (types) |configured_types| {
                    for (configured_types) |type_value| {
                        if (std.mem.eql(u8, try configuredCommentTypeName(type_value), name)) break;
                    } else return error.default_comment_type_not_configured;
                } else {
                    for (default_comment_types) |comment_type| {
                        if (std.mem.eql(u8, comment_type, name)) break;
                    } else return error.default_comment_type_not_configured;
                }
            }
        }
    }

    if (root.get("diff")) |diff_value| {
        const diff = switch (diff_value) {
            .object => |object| object,
            else => return error.diff_not_object,
        };
        if (!onlyFields(diff, &.{ "wrapLines", "relativeLineNumbers" })) return error.unknown_diff_field;
        if (diff.get("wrapLines")) |wrap_lines_value| {
            if (wrap_lines_value != .bool) return error.wrap_lines_not_boolean;
        }
        if (diff.get("relativeLineNumbers")) |relative_line_numbers_value| {
            if (relative_line_numbers_value != .bool) return error.relative_line_numbers_not_boolean;
        }
    }

    const keybindings_value = root.get("keybindings") orelse return;
    const keybindings = switch (keybindings_value) {
        .object => |object| object,
        else => return error.keybindings_not_object,
    };
    if (!onlyFields(keybindings, &.{ "normal", "leader" })) return error.unknown_keybindings_field;

    if (keybindings.get("leader")) |leader_value| {
        const leader = switch (leader_value) {
            .string => |string| string,
            else => return error.leader_not_string,
        };
        if (leader.len == 0) return error.empty_leader;
        if (!std.unicode.utf8ValidateSlice(leader)) return error.invalid_utf8_leader;
    }

    const normal_value = keybindings.get("normal") orelse return;
    const normal = switch (normal_value) {
        .object => |object| object,
        else => return error.normal_not_object,
    };
    var bindings = normal.iterator();
    while (bindings.next()) |binding| {
        if (binding.key_ptr.len == 0) return error.empty_action;
        try validateSequences(binding.value_ptr.*);
    }
}

fn configuredCommentTypeName(value: std.json.Value) SchemaError![]const u8 {
    const entry = switch (value) {
        .object => |object| object,
        else => return error.comment_type_not_object,
    };
    if (!onlyFields(entry, &comment_type_fields)) return error.unknown_comment_type_field;
    const name_value = entry.get("name") orelse return error.comment_type_name_not_string;
    const name = switch (name_value) {
        .string => |string| string,
        else => return error.comment_type_name_not_string,
    };
    if (std.mem.trim(u8, name, &std.ascii.whitespace).len == 0) return error.blank_comment_type;
    if (std.mem.indexOfAny(u8, name, "\r\n") != null) return error.multiline_comment_type;
    if (entry.get("description")) |description| {
        if (description != .string) return error.comment_type_description_not_string;
    }
    return name;
}

fn isApplicationAction(catalog: std.json.Value, name: []const u8) bool {
    for (catalog.array.items) |action| {
        if (std.mem.eql(u8, action.object.get("id").?.string, name)) return true;
    }
    return false;
}

// Match JavaScript's whitespace set, including Unicode spaces and BOM.
fn containsWhitespace(name: []const u8) bool {
    const view = std.unicode.Utf8View.init(name) catch return true;
    var iterator = view.iterator();
    while (iterator.nextCodepoint()) |point| {
        if (point <= std.math.maxInt(u8) and std.ascii.isWhitespace(@intCast(point))) return true;
        // std.ascii covers ASCII only; retain JavaScript's additional Unicode
        // whitespace so frontend and backend alias validation agree.
        switch (point) {
            '\u{00a0}' => return true, // No-break space
            '\u{1680}' => return true, // Ogham space mark
            '\u{2000}'...'\u{200a}' => return true, // En quad through hair space
            '\u{2028}', '\u{2029}' => return true, // Line and paragraph separators
            '\u{202f}' => return true, // Narrow no-break space
            '\u{205f}' => return true, // Medium mathematical space
            '\u{3000}' => return true, // Ideographic space
            '\u{feff}' => return true, // Byte-order mark
            else => {},
        }
    }
    return false;
}

fn validateSequences(value: std.json.Value) SchemaError!void {
    const sequences = switch (value) {
        .array => |array| array.items,
        else => return error.sequences_not_array,
    };
    for (sequences) |sequence_value| {
        const sequence = switch (sequence_value) {
            .array => |array| array.items,
            else => return error.sequence_not_array,
        };
        if (sequence.len == 0) return error.empty_sequence;
        for (sequence) |key_value| {
            const key = switch (key_value) {
                .string => |string| string,
                else => return error.key_not_string,
            };
            if (key.len == 0) return error.empty_key;
            if (!std.unicode.utf8ValidateSlice(key)) return error.invalid_utf8_key;
        }
    }
}

fn onlyFields(object: std.json.ObjectMap, allowed: []const []const u8) bool {
    var fields = object.iterator();
    while (fields.next()) |field| {
        for (allowed) |name| {
            if (std.mem.eql(u8, field.key_ptr.*, name)) break;
        } else return false;
    }
    return true;
}

fn schemaErrorMessage(schema_error: SchemaError) []const u8 {
    return switch (schema_error) {
        error.executables_not_object => "user configuration executables must be a JSON object",
        error.unknown_executables_field => "user configuration executables contains an unsupported field; use git, gh, or rg",
        error.invalid_executable_path => "each executables value must be a non-empty absolute path string without null bytes",
        error.invalid_command_line => "user configuration commandLine must be an object with an optional aliases object",
        error.invalid_alias_name => "commandLine alias names must be non-empty and contain no whitespace",
        error.alias_shadows_action => "commandLine aliases cannot shadow canonical application actions",
        error.unknown_alias_target => "commandLine alias targets must be canonical application action identifiers",
        error.duplicate_field => "user configuration contains a duplicate JSON field",
        error.root_not_object => "user configuration root must be a JSON object",
        error.unknown_root_field => "user configuration contains an unsupported top-level field",
        error.keybindings_not_object => "user configuration keybindings must be a JSON object",
        error.unknown_keybindings_field => "user configuration keybindings contains an unsupported field",
        error.normal_not_object => "user configuration keybindings.normal must be a JSON object",
        error.leader_not_string => "user configuration keybindings.leader must be a string",
        error.empty_leader => "user configuration keybindings.leader cannot be empty",
        error.invalid_utf8_leader => "user configuration keybindings.leader must contain valid UTF-8",
        error.empty_action => "user configuration keybindings.normal action identifiers cannot be empty",
        error.sequences_not_array => "each keybindings.normal action must contain a list of key sequences",
        error.sequence_not_array => "each keybinding sequence must be an ordered array of keys",
        error.empty_sequence => "keybinding sequences cannot be empty",
        error.key_not_string => "each keybinding key must be a string",
        error.empty_key => "keybinding keys cannot be empty",
        error.invalid_utf8_key => "keybinding keys must contain valid UTF-8",
        error.diff_not_object => "user configuration diff must be a JSON object",
        error.unknown_diff_field => "user configuration diff contains an unsupported field",
        error.wrap_lines_not_boolean => "user configuration diff.wrapLines must be a boolean",
        error.relative_line_numbers_not_boolean => "user configuration diff.relativeLineNumbers must be a boolean",
        error.comments_not_object => "user configuration comments must be a JSON object",
        error.unknown_comments_field => "user configuration comments contains an unsupported field",
        error.comment_types_not_array => "user configuration comments.types must be an array",
        error.comment_type_not_object => "each comments.types entry must be an object such as {\"name\":\"ISSUE\"}; replace \"ISSUE\" with {\"name\":\"ISSUE\"}",
        error.comment_type_name_not_string => "each comments.types entry requires a string name",
        error.unknown_comment_type_field => "each comments.types entry supports only name and description",
        error.comment_type_description_not_string => "each comments.types description must be a string",
        error.blank_comment_type => "comments.types entry names cannot be blank",
        error.multiline_comment_type => "comments.types entry names cannot contain line breaks",
        error.duplicate_comment_type => "comments.types entry names must be unique",
        error.default_comment_type_not_string_or_null => "user configuration comments.defaultType must be a string or null",
        error.default_comment_type_not_configured => "user configuration comments.defaultType must match a configured type",
        error.comment_intro_not_string => "user configuration comments.intro must be a string",
        error.comment_outro_not_string => "user configuration comments.outro must be a string",
        error.show_type_descriptions_not_boolean => "user configuration comments.showTypeDescriptions must be a boolean",
    };
}

fn emptySnapshot() config.Snapshot {
    return .{
        .configuration = .{ .object = .empty },
        .diagnostic = null,
    };
}

fn diagnosticSnapshot(
    code: config.DiagnosticCode,
    message: []const u8,
    path: []const u8,
) config.Snapshot {
    return .{
        .configuration = .{ .object = .empty },
        .diagnostic = .{ .code = code, .message = message, .path = path },
    };
}

test "executable settings are optional and preserve literal absolute paths" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    for ([_][]const u8{ "{}", "{\"executables\":{}}" }) |input| {
        try std.testing.expect((try parseConfiguration(allocator, input)) == .configuration);
    }
    for ([_][]const u8{ "git", "gh", "rg" }) |tool| {
        const input = try std.fmt.allocPrint(allocator, "{{\"executables\":{{\"{s}\":\"/Tools With Spaces/$HOME/tool ~ --flag\"}}}}", .{tool});
        const parsed = try parseConfiguration(allocator, input);
        try std.testing.expect(parsed == .configuration);
        const paths = parsed.configuration.object.get("executables").?.object;
        try std.testing.expectEqual(@as(usize, 1), paths.count());
        try std.testing.expectEqualStrings("/Tools With Spaces/$HOME/tool ~ --flag", paths.get(tool).?.string);
    }
    const all = try parseConfiguration(allocator,
        \\{"executables":{"git":"/usr/bin/git","gh":"/opt/homebrew/bin/gh","rg":"/opt/homebrew/bin/rg"}}
    );
    try std.testing.expect(all == .configuration);
    try std.testing.expectEqual(@as(usize, 3), all.configuration.object.get("executables").?.object.count());
}

test "invalid executable settings use configuration schema diagnostics" {
    var temporary = std.testing.tmpDir(.{});
    defer temporary.cleanup();
    const home = try temporary.dir.realPathFileAlloc(std.testing.io, ".", std.testing.allocator);
    defer std.testing.allocator.free(home);
    try temporary.dir.createDirPath(std.testing.io, ".config/rvw");
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    var inputs: std.ArrayList([]const u8) = .empty;
    for ([_][]const u8{ "null", "[]", "\"git\"", "42", "true" }) |value| {
        try inputs.append(allocator, try std.fmt.allocPrint(allocator, "{{\"executables\":{s}}}", .{value}));
    }
    try inputs.append(allocator,
        \\{"executables":{"unknown":"/usr/bin/tool"}}
    );
    for ([_][]const u8{ "git", "gh", "rg" }) |tool| {
        for ([_][]const u8{
            "null",     "[]",         "{}",             "42",                 "true",                           "\"\"", "\" \"",
            "\"tool\"", "\"./tool\"", "\"~/bin/tool\"", "\"$HOME/bin/tool\"", "\"/usr/bin/tool\\u0000--flag\"",
        }) |value| {
            try inputs.append(allocator, try std.fmt.allocPrint(allocator, "{{\"executables\":{{\"{s}\":{s}}}}}", .{ tool, value }));
        }
    }
    for (inputs.items) |input| {
        try temporary.dir.writeFile(std.testing.io, .{ .sub_path = relative_configuration_path, .data = input });
        var loaded = try load(std.testing.allocator, std.testing.io, .{ .home = home });
        defer loaded.deinit();
        const diagnostic = loaded.snapshot.diagnostic orelse return error.TestUnexpectedResult;
        try std.testing.expectEqual(config.DiagnosticCode.invalid_schema, diagnostic.code);
        try std.testing.expect(std.mem.indexOf(u8, diagnostic.message, "executables") != null);
        try std.testing.expect(std.mem.endsWith(u8, diagnostic.path, relative_configuration_path));
        try std.testing.expectEqual(@as(usize, 0), loaded.snapshot.configuration.object.count());
    }
}

test "configuration path resolves below the user home directory" {
    const path = try resolvePath(std.testing.allocator, "/Users/example");
    defer std.testing.allocator.free(path.?);
    try std.testing.expectEqualStrings(
        "/Users/example/.config/rvw/config.json",
        path.?,
    );
    try std.testing.expect((try resolvePath(std.testing.allocator, null)) == null);
}

test "valid keybinding configuration preserves ordered multi-key sequences" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const parsed = try parseConfiguration(arena.allocator(),
        \\{
        \\  "keybindings": {
        \\    "normal": {
        \\      "focus.file_tree": [["g", "t"], ["<C-w>", "h"]],
        \\      "comments.copy": []
        \\    }
        \\  }
        \\}
    );
    const configuration = switch (parsed) {
        .configuration => |value| value,
        else => return error.TestUnexpectedResult,
    };
    const root = configuration.object;
    const keybindings = root.get("keybindings").?.object;
    const normal = keybindings.get("normal").?.object;
    const sequences = normal.get("focus.file_tree").?.array.items;
    try std.testing.expectEqual(@as(usize, 2), sequences.len);
    try std.testing.expectEqualStrings("g", sequences[0].array.items[0].string);
    try std.testing.expectEqualStrings("t", sequences[0].array.items[1].string);
    try std.testing.expectEqualStrings("<C-w>", sequences[1].array.items[0].string);
    try std.testing.expectEqualStrings("h", sequences[1].array.items[1].string);
    try std.testing.expectEqual(@as(usize, 0), normal.get("comments.copy").?.array.items.len);
}

test "codebase search modes accept independent bindings and command aliases" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const parsed = try parseConfiguration(arena.allocator(),
        \\{
        \\  "keybindings": {"normal": {
        \\    "codebase_search.open": [["<leader>", "g"]],
        \\    "codebase_search.open.all": [["<leader>", "G"]]
        \\  }},
        \\  "commandLine": {"aliases": {
        \\    "search": "codebase_search.open",
        \\    "searchAll": "codebase_search.open.all"
        \\  }}
        \\}
    );
    try std.testing.expect(parsed == .configuration);
    const normal = parsed.configuration.object.get("keybindings").?.object.get("normal").?.object;
    try std.testing.expectEqualStrings("g", normal.get("codebase_search.open").?.array.items[0].array.items[1].string);
    try std.testing.expectEqualStrings("G", normal.get("codebase_search.open.all").?.array.items[0].array.items[1].string);
    const disabled = try parseConfiguration(arena.allocator(),
        \\{"keybindings":{"normal":{"codebase_search.open":[],"codebase_search.open.all":[]}}}
    );
    try std.testing.expect(disabled == .configuration);
}

test "shared item actions accept new configuration names and reject old alias targets" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();
    const parsed = try parseConfiguration(allocator,
        \\{"keybindings":{"normal":{"item.next":[["<leader>","j"]],"item.previous":[["<leader>","k"]],"item.activate":[["<Enter>"]]}},"commandLine":{"aliases":{"next":"item.next","previous":"item.previous","activate":"item.activate"}}}
    );
    try std.testing.expect(parsed == .configuration);
    for ([_][]const u8{ "file.open.next", "file.open.previous", "file_tree.item.activate", "comments.location.open" }) |action| {
        const input = try std.fmt.allocPrint(allocator, "{{\"commandLine\":{{\"aliases\":{{\"move\":\"{s}\"}}}}}}", .{action});
        const invalid = try parseConfiguration(allocator, input);
        try std.testing.expect(invalid == .invalid_schema);
        try std.testing.expectEqual(error.unknown_alias_target, invalid.invalid_schema);
    }
}

test "overlay submission accepts modified keys and command aliases" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const parsed = try parseConfiguration(arena.allocator(),
        \\{"keybindings":{"normal":{"overlay.submit":[["<S-Enter>"],["<leader>","x"]]}},"commandLine":{"aliases":{"submit":"overlay.submit"}}}
    );
    try std.testing.expect(parsed == .configuration);
    const aliases = parsed.configuration.object.get("commandLine").?.object.get("aliases").?.object;
    try std.testing.expectEqualStrings("overlay.submit", aliases.get("submit").?.string);
}

test "malformed JSON and invalid keybinding schema are distinct" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    const malformed = try parseConfiguration(arena.allocator(), "{");
    try std.testing.expect(malformed == .malformed_json);

    const invalid = try parseConfiguration(arena.allocator(),
        \\{"keybindings":{"normal":{"cursor.up":["k"]}}}
    );
    try std.testing.expect(invalid == .invalid_schema);
    try std.testing.expectEqual(error.sequence_not_array, invalid.invalid_schema);
}

test "keybindings.leader is preserved and schema-validated" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    const valid = try parseConfiguration(arena.allocator(),
        \\{"keybindings":{"leader":"\\","normal":{}}}
    );
    const configuration = switch (valid) {
        .configuration => |value| value,
        else => return error.TestUnexpectedResult,
    };
    const leader = configuration.object.get("keybindings").?.object.get("leader").?.string;
    try std.testing.expectEqualStrings("\\", leader);

    const not_string = try parseConfiguration(arena.allocator(),
        \\{"keybindings":{"leader":5}}
    );
    try std.testing.expect(not_string == .invalid_schema);
    try std.testing.expectEqual(error.leader_not_string, not_string.invalid_schema);

    const empty = try parseConfiguration(arena.allocator(),
        \\{"keybindings":{"leader":""}}
    );
    try std.testing.expect(empty == .invalid_schema);
    try std.testing.expectEqual(error.empty_leader, empty.invalid_schema);
}

test "leader diagnostics describe the invalid keybindings field" {
    try std.testing.expectEqualStrings(
        "user configuration keybindings.leader must be a string",
        schemaErrorMessage(error.leader_not_string),
    );
    try std.testing.expectEqualStrings(
        "user configuration keybindings.leader cannot be empty",
        schemaErrorMessage(error.empty_leader),
    );
    try std.testing.expectEqualStrings(
        "user configuration keybindings.leader must contain valid UTF-8",
        schemaErrorMessage(error.invalid_utf8_leader),
    );
}

test "diff settings are preserved and schema-validated" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    const valid = try parseConfiguration(arena.allocator(),
        \\{"diff":{"wrapLines":false,"relativeLineNumbers":true}}
    );
    const configuration = switch (valid) {
        .configuration => |value| value,
        else => return error.TestUnexpectedResult,
    };
    try std.testing.expect(!configuration.object.get("diff").?.object.get("wrapLines").?.bool);
    try std.testing.expect(configuration.object.get("diff").?.object.get("relativeLineNumbers").?.bool);

    const not_object = try parseConfiguration(arena.allocator(),
        \\{"diff":[]}
    );
    try std.testing.expect(not_object == .invalid_schema);
    try std.testing.expectEqual(error.diff_not_object, not_object.invalid_schema);

    const unknown_field = try parseConfiguration(arena.allocator(),
        \\{"diff":{"wrap":true}}
    );
    try std.testing.expect(unknown_field == .invalid_schema);
    try std.testing.expectEqual(error.unknown_diff_field, unknown_field.invalid_schema);

    const not_boolean = try parseConfiguration(arena.allocator(),
        \\{"diff":{"wrapLines":"yes"}}
    );
    try std.testing.expect(not_boolean == .invalid_schema);
    try std.testing.expectEqual(error.wrap_lines_not_boolean, not_boolean.invalid_schema);

    const relative_not_boolean = try parseConfiguration(arena.allocator(),
        \\{"diff":{"relativeLineNumbers":"yes"}}
    );
    try std.testing.expect(relative_not_boolean == .invalid_schema);
    try std.testing.expectEqual(error.relative_line_numbers_not_boolean, relative_not_boolean.invalid_schema);
}

test "diff diagnostics describe the invalid diff field" {
    try std.testing.expectEqualStrings(
        "user configuration diff must be a JSON object",
        schemaErrorMessage(error.diff_not_object),
    );
    try std.testing.expectEqualStrings(
        "user configuration diff contains an unsupported field",
        schemaErrorMessage(error.unknown_diff_field),
    );
    try std.testing.expectEqualStrings(
        "user configuration diff.wrapLines must be a boolean",
        schemaErrorMessage(error.wrap_lines_not_boolean),
    );
    try std.testing.expectEqualStrings(
        "user configuration diff.relativeLineNumbers must be a boolean",
        schemaErrorMessage(error.relative_line_numbers_not_boolean),
    );
}

test "comment types preserve order and validate defaults" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    const valid = try parseConfiguration(arena.allocator(),
        \\{"comments":{"types":[{"name":"BUG","description":"Must fix"},{"name":"IDEA"}],"defaultType":"IDEA","showTypeDescriptions":false,"intro":"Review first\nThen fix","outro":"Summarize"}}
    );
    const configuration = switch (valid) {
        .configuration => |value| value,
        else => return error.TestUnexpectedResult,
    };
    const comments = configuration.object.get("comments").?.object;
    const types = comments.get("types").?.array.items;
    try std.testing.expectEqualStrings("BUG", types[0].object.get("name").?.string);
    try std.testing.expectEqualStrings("Must fix", types[0].object.get("description").?.string);
    try std.testing.expectEqualStrings("IDEA", types[1].object.get("name").?.string);
    try std.testing.expect(types[1].object.get("description") == null);
    try std.testing.expect(!comments.get("showTypeDescriptions").?.bool);
    try std.testing.expectEqualStrings("IDEA", comments.get("defaultType").?.string);
    try std.testing.expectEqualStrings("Review first\nThen fix", comments.get("intro").?.string);
    try std.testing.expectEqualStrings("Summarize", comments.get("outro").?.string);

    const built_in_default = try parseConfiguration(arena.allocator(),
        \\{"comments":{"defaultType":"ISSUE"}}
    );
    try std.testing.expect(built_in_default == .configuration);

    for ([_]struct { input: []const u8, expected: SchemaError }{
        .{ .input = "{\"comments\":[]}", .expected = error.comments_not_object },
        .{ .input = "{\"comments\":{\"types\":\"ISSUE\"}}", .expected = error.comment_types_not_array },
        .{ .input = "{\"comments\":{\"types\":[\"ISSUE\"]}}", .expected = error.comment_type_not_object },
        .{ .input = "{\"comments\":{\"types\":[{\"description\":\"Must fix\"}]}}", .expected = error.comment_type_name_not_string },
        .{ .input = "{\"comments\":{\"types\":[{\"name\":\"\"}]}}", .expected = error.blank_comment_type },
        .{ .input = "{\"comments\":{\"types\":[{\"name\":\" \"}]}}", .expected = error.blank_comment_type },
        .{ .input = "{\"comments\":{\"types\":[{\"name\":\"A\\nB\"}]}}", .expected = error.multiline_comment_type },
        .{ .input = "{\"comments\":{\"types\":[{\"name\":\"BUG\"},{\"name\":\"BUG\"}]}}", .expected = error.duplicate_comment_type },
        .{ .input = "{\"comments\":{\"types\":[{\"name\":\"BUG\",\"description\":42}]}}", .expected = error.comment_type_description_not_string },
        .{ .input = "{\"comments\":{\"types\":[{\"name\":\"BUG\",\"color\":\"red\"}]}}", .expected = error.unknown_comment_type_field },
        .{ .input = "{\"comments\":{\"types\":[{\"name\":\"BUG\"}],\"defaultType\":\"IDEA\"}}", .expected = error.default_comment_type_not_configured },
        .{ .input = "{\"comments\":{\"defaultType\":\"OTHER\"}}", .expected = error.default_comment_type_not_configured },
        .{ .input = "{\"comments\":{\"intro\":null}}", .expected = error.comment_intro_not_string },
        .{ .input = "{\"comments\":{\"outro\":42}}", .expected = error.comment_outro_not_string },
        .{ .input = "{\"comments\":{\"showTypeDescriptions\":\"yes\"}}", .expected = error.show_type_descriptions_not_boolean },
        .{ .input = "{\"comments\":{\"showReviewSource\":true}}", .expected = error.unknown_comments_field },
    }) |case| {
        const parsed = try parseConfiguration(arena.allocator(), case.input);
        try std.testing.expect(parsed == .invalid_schema);
        try std.testing.expectEqual(case.expected, parsed.invalid_schema);
    }
}

test "legacy string comment types explain the object format" {
    try std.testing.expectEqualStrings(
        "each comments.types entry must be an object such as {\"name\":\"ISSUE\"}; replace \"ISSUE\" with {\"name\":\"ISSUE\"}",
        schemaErrorMessage(error.comment_type_not_object),
    );
}

test "loader reads and serializes the user configuration file" {
    var temporary = std.testing.tmpDir(.{});
    defer temporary.cleanup();
    const home = try temporary.dir.realPathFileAlloc(std.testing.io, ".", std.testing.allocator);
    defer std.testing.allocator.free(home);
    try temporary.dir.createDirPath(std.testing.io, ".config/rvw");
    try temporary.dir.writeFile(std.testing.io, .{
        .sub_path = relative_configuration_path,
        .data =
        \\{"keybindings":{"normal":{"focus.file_tree":[["g","t"]]}},"diff":{"relativeLineNumbers":true}}
        ,
    });

    var loaded = try load(std.testing.allocator, std.testing.io, .{ .home = home });
    defer loaded.deinit();
    const encoded = try std.json.Stringify.valueAlloc(
        std.testing.allocator,
        loaded.snapshot,
        .{},
    );
    defer std.testing.allocator.free(encoded);
    try std.testing.expectEqualStrings(
        "{\"configuration\":{\"keybindings\":{\"normal\":{\"focus.file_tree\":[[\"g\",\"t\"]]}},\"diff\":{\"relativeLineNumbers\":true}},\"diagnostic\":null}",
        encoded,
    );
}

test "loader follows a symbolic link to the user configuration file" {
    var temporary = std.testing.tmpDir(.{});
    defer temporary.cleanup();
    const home = try temporary.dir.realPathFileAlloc(std.testing.io, ".", std.testing.allocator);
    defer std.testing.allocator.free(home);
    try temporary.dir.createDirPath(std.testing.io, ".config/rvw");
    try temporary.dir.writeFile(std.testing.io, .{
        .sub_path = "linked-config.json",
        .data =
        \\{"keybindings":{"normal":{"focus.file_tree":[["g","t"]]}}}
        ,
    });
    try temporary.dir.symLink(
        std.testing.io,
        "../../linked-config.json",
        relative_configuration_path,
        .{},
    );

    var loaded = try load(std.testing.allocator, std.testing.io, .{ .home = home });
    defer loaded.deinit();
    try std.testing.expect(loaded.snapshot.diagnostic == null);
    const normal = loaded.snapshot.configuration.object
        .get("keybindings").?.object
        .get("normal").?.object;
    const sequence = normal.get("focus.file_tree").?.array.items[0].array.items;
    try std.testing.expectEqualStrings("g", sequence[0].string);
    try std.testing.expectEqualStrings("t", sequence[1].string);
}

test "loader reports malformed JSON and invalid schema without failing" {
    var temporary = std.testing.tmpDir(.{});
    defer temporary.cleanup();
    const home = try temporary.dir.realPathFileAlloc(std.testing.io, ".", std.testing.allocator);
    defer std.testing.allocator.free(home);
    try temporary.dir.createDirPath(std.testing.io, ".config/rvw");

    try temporary.dir.writeFile(std.testing.io, .{
        .sub_path = relative_configuration_path,
        .data = "{",
    });
    var malformed = try load(std.testing.allocator, std.testing.io, .{ .home = home });
    defer malformed.deinit();
    try std.testing.expectEqual(config.DiagnosticCode.malformed_json, malformed.snapshot.diagnostic.?.code);
    try std.testing.expectEqual(@as(usize, 0), malformed.snapshot.configuration.object.count());

    try temporary.dir.writeFile(std.testing.io, .{
        .sub_path = relative_configuration_path,
        .data = "{\"keybindings\":[]}",
    });
    var invalid = try load(std.testing.allocator, std.testing.io, .{ .home = home });
    defer invalid.deinit();
    try std.testing.expectEqual(config.DiagnosticCode.invalid_schema, invalid.snapshot.diagnostic.?.code);
    try std.testing.expectEqual(@as(usize, 0), invalid.snapshot.configuration.object.count());

    try temporary.dir.writeFile(std.testing.io, .{
        .sub_path = relative_configuration_path,
        .data = "{\"comments\":{\"intro\":null}}",
    });
    var invalid_intro = try load(std.testing.allocator, std.testing.io, .{ .home = home });
    defer invalid_intro.deinit();
    try std.testing.expectEqual(config.DiagnosticCode.invalid_schema, invalid_intro.snapshot.diagnostic.?.code);
    try std.testing.expectEqualStrings("user configuration comments.intro must be a string", invalid_intro.snapshot.diagnostic.?.message);
    try std.testing.expectEqual(@as(usize, 0), invalid_intro.snapshot.configuration.object.count());

    try temporary.dir.writeFile(std.testing.io, .{
        .sub_path = relative_configuration_path,
        .data = "{\"comments\":{\"types\":[\"ISSUE\"]}}",
    });
    var legacy_types = try load(std.testing.allocator, std.testing.io, .{ .home = home });
    defer legacy_types.deinit();
    try std.testing.expectEqual(config.DiagnosticCode.invalid_schema, legacy_types.snapshot.diagnostic.?.code);
    try std.testing.expectEqualStrings(
        "each comments.types entry must be an object such as {\"name\":\"ISSUE\"}; replace \"ISSUE\" with {\"name\":\"ISSUE\"}",
        legacy_types.snapshot.diagnostic.?.message,
    );
    try std.testing.expectEqual(@as(usize, 0), legacy_types.snapshot.configuration.object.count());

    try temporary.dir.writeFile(std.testing.io, .{
        .sub_path = relative_configuration_path,
        .data = "{\"comments\":{\"showReviewSource\":true}}",
    });
    var removed_source_option = try load(std.testing.allocator, std.testing.io, .{ .home = home });
    defer removed_source_option.deinit();
    try std.testing.expectEqual(config.DiagnosticCode.invalid_schema, removed_source_option.snapshot.diagnostic.?.code);
    try std.testing.expectEqualStrings("user configuration comments contains an unsupported field", removed_source_option.snapshot.diagnostic.?.message);
    try std.testing.expectEqual(@as(usize, 0), removed_source_option.snapshot.configuration.object.count());
}

test "missing configuration is empty while read failures are diagnosed" {
    var temporary = std.testing.tmpDir(.{});
    defer temporary.cleanup();
    const home = try temporary.dir.realPathFileAlloc(std.testing.io, ".", std.testing.allocator);
    defer std.testing.allocator.free(home);

    var missing = try load(std.testing.allocator, std.testing.io, .{ .home = home });
    defer missing.deinit();
    try std.testing.expectEqual(@as(usize, 0), missing.snapshot.configuration.object.count());
    try std.testing.expect(missing.snapshot.diagnostic == null);

    try temporary.dir.createDirPath(std.testing.io, relative_configuration_path);
    var unreadable = try load(std.testing.allocator, std.testing.io, .{ .home = home });
    defer unreadable.deinit();
    try std.testing.expectEqual(config.DiagnosticCode.file_read_failure, unreadable.snapshot.diagnostic.?.code);
}

test "command aliases share the application catalog and diagnose invalid configuration" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const valid = try parseConfiguration(arena.allocator(),
        \\{"commandLine":{"aliases":{"clear":"comments.clear","wipe":"comments.clear","cmd":"command_line.open"}}}
    );
    try std.testing.expect(valid == .configuration);
    try std.testing.expectEqualStrings("comments.clear", valid.configuration.object.get("commandLine").?.object.get("aliases").?.object.get("clear").?.string);
    for ([_][]const u8{
        \\{"commandLine":null}
        ,
        \\{"commandLine":{"other":{}}}
        ,
        \\{"commandLine":{"aliases":[]}}
        ,
        \\{"commandLine":{"aliases":null}}
        ,
        \\{"commandLine":{"aliases":{"":"comments.clear"}}}
        ,
        \\{"commandLine":{"aliases":{"two words":"comments.clear"}}}
        ,
        \\{"commandLine":{"aliases":{"a\u00a0b":"comments.clear"}}}
        ,
        \\{"commandLine":{"aliases":{"a\ufeffb":"comments.clear"}}}
        ,
        \\{"commandLine":{"aliases":{"comments.clear":"review.reload"}}}
        ,
        \\{"commandLine":{"aliases":{"clear":"missing"}}}
        ,
        \\{"commandLine":{"aliases":{"clear":5}}}
        ,
        \\{"commandLine":{"aliases":{"clear":"wipe","wipe":"comments.clear"}}}
        ,
    }) |input| {
        const parsed = try parseConfiguration(arena.allocator(), input);
        try std.testing.expect(parsed == .invalid_schema);
        try std.testing.expect(std.mem.indexOf(u8, schemaErrorMessage(parsed.invalid_schema), "commandLine") != null);
    }
}

test "invalid aliases load defaults with a diagnostic" {
    var temporary = std.testing.tmpDir(.{});
    defer temporary.cleanup();
    const home = try temporary.dir.realPathFileAlloc(std.testing.io, ".", std.testing.allocator);
    defer std.testing.allocator.free(home);
    try temporary.dir.createDirPath(std.testing.io, ".config/rvw");
    try temporary.dir.writeFile(std.testing.io, .{
        .sub_path = relative_configuration_path,
        .data =
        \\{"commandLine":{"aliases":{"clear":"unknown"}}}
        ,
    });
    var loaded = try load(std.testing.allocator, std.testing.io, .{ .home = home });
    defer loaded.deinit();
    try std.testing.expectEqual(config.DiagnosticCode.invalid_schema, loaded.snapshot.diagnostic.?.code);
    try std.testing.expectEqual(@as(usize, 0), loaded.snapshot.configuration.object.count());
    try std.testing.expect(std.mem.endsWith(u8, loaded.snapshot.diagnostic.?.path, relative_configuration_path));
}

# Proposal

## Why

Copied line comments omit the diff side, so the same path and line number can refer to different code. Issue [#328](https://github.com/HayesBarber/rvw/issues/328) requests enough location data for readers and agents to identify the correct file version.

## What Changes

- Use `path:side:line` or `path:side:start-end` for each copied line comment.
- Use the stored comment side for the label. For example: `- src/example.zig:old:42-46 - [ISSUE] Check this range`.
- Define `old` and `new` as file versions. Include the stored side for unchanged lines. Line comments on files outside the changeset retain their stored `new` side.
- Preserve paths, line numbers, optional types, comment bodies, and comment order.
- Keep file and review comments in their current format, without a side label.

## Capabilities

### New Capabilities

- `review-markdown-export`: Markdown output for copied review comments, including diff side labels for line comments.

### Modified Capabilities

None. The project has no existing main specs.

## Impact

- Update line comment output and expected strings in `src/output/markdown.zig`.
- Update clipboard output checks in `src/app/core.zig`.
- Use the existing `CommentTarget.line.side` field in `src/app/model.zig`; no data migration or API change is required.
- Copied line locations gain a side between the path and line number. Consumers that parse `path:line` must accept `path:side:line`.
- No new dependencies, settings, or agent skills are required.

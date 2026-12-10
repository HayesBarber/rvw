# Design

## Context

See `proposal.md` for the reason for this change. The project has no main specs for Markdown output.

`CommentTarget.line` already stores `side` as `old` or `new`. The `writeComment` function in `src/output/markdown.zig` writes the path and line location but omits that field. The serializer already sorts line comments by start line, end line, and side.

The copy command in `src/app/core.zig` passes stored comments to the serializer, then copies its output to the clipboard. Existing serializer tests and the core clipboard test assert exact output strings.

`normalizeCommentRange` in `frontend/src/components/diff-pane/comment-annotations.js` stores `new` for a normal file selection without a renderer side. Its existing test confirms this behavior. Thus, line comments on files outside the changeset still have a stored side.

## Goals / Non-Goals

**Goals:**

- Use the stored side at the common Markdown output point.
- Resolve the issue's open format choice before implementation.
- Verify the serialized text and the text sent to the clipboard.

**Non-Goals:**

- Change the comment model, persistence, API, frontend, or sort rules.
- Add output settings, side inference, or agent-specific instructions.
- Specify unrelated Markdown behavior that this change does not affect.

## Decisions

1. **Use `path:side:line` and `path:side:start-end`.** This compact format keeps the version and line location together. It is shorter than a parenthesized side suffix. Single-letter side markers would be less clear. The side identifies a file version, including for unchanged lines and files outside the changeset.
2. **Read `target.side` in the line branch of `writeComment`.** Write the lowercase enum name between the path and start line, with a colon on each side. Retain the current range handling. This uses the same source as storage and sorting. Inferring the side from diff content would duplicate data and could select the wrong version.
3. **Keep the current copy path.** The core already copies the serializer result. A separate clipboard formatter would duplicate behavior. No model change or migration is needed.
4. **Use output tests at both existing boundaries.** In serializer tests, cover both sides and both location forms, equal locations on opposite sides, optional types, escaping, and multiline bodies. Include comments on unchanged lines and files outside the changeset. Update current exact-output checks. In the core clipboard test, include both sides and check the copied text with the current configuration cases. This verifies that the label reaches the user.

## Risks / Trade-offs

- [Consumers can parse the old `path:line` format] → Record the format change in the proposal and use exact-output tests for `path:side:line` and ranges.
- [A side can be omitted for a less common comment form] → Cover old and new sides with single lines and ranges. Use a mixed export to check file and review comments.
- [A formatting edit can change nearby content] → Retain the current formatting helpers and update only expected line locations in existing tests.

## Migration Plan

Ship the serializer change through the normal release process. Existing stored comments already have a side. No migration is required. To reverse the output change, revert the serializer and test changes together.

# Tasks

## 1. Add diff side labels to Markdown output

- [x] 1.1 Update the line branch of `writeComment` in `src/output/markdown.zig` to use `path:side:line` or `path:side:start-end`, with the stored lowercase `old` or `new` side. Update all affected expected strings in the serializer and `src/app/core.zig`. Add serializer cases for both sides with single lines and ranges, equal locations on opposite sides, optional types, escaped types, and multiline bodies. Include comments on unchanged lines and files outside the changeset; confirm that their stored sides remain in the output. Check the existing frontend file selection test that stores `new`. Check that file and review comments, order, and surrounding text stay unchanged. Verify with `zig fmt --check src/output/markdown.zig src/app/core.zig` and `zig build test`. Mark this checkbox complete and commit the implementation, tests, and change plan together.

## 2. Verify both sides through the clipboard command

- [ ] 2.1 Extend the existing core clipboard test in `src/app/core.zig` with an old side range alongside its new side single line. Check both labels in the exact copied text for the default, configured, and disabled type description cases. Retain the comment count and no-comment error checks. Verify with `zig fmt --check src/app/core.zig` and `zig build test`. Mark this checkbox complete and commit the test change and checkbox update together.

---
name: rvw
description: Recognize and read review comments pasted from Rvw, a code review and annotation tool. Use when a user shares an Rvw review or asks about its copied Markdown.
---

# Rvw review comments

Users review code in Rvw, add comments, and copy the comments as Markdown into an agent conversation.

## Recognize the export

Look for `# Reviewing <repository>: <source>` and the comment section headings. The user can also identify the text as an Rvw export. The first heading gives the repository name and the review source, such as the working tree or a pull request.

- `Comment Types` is an optional list of descriptions for any number of configured types. A comment can have a `[TYPE]` tag.
- `Review comments` contains comments about the review as a whole.
- `File and line comments` contains comments on a file or on lines in a file. A file comment starts with its path. A line comment starts with its path, its diff side (`old` or `new`), and a line number or range. The side identifies the file version in the comparison.

Each comment section appears only when it has comments. The user can configure an intro before the sections and an outro after them.

## Follow the user's request

Take the requested action and response format from the surrounding request and any configured intro or outro. If the user gives no action, leave the action open.

## Example

```markdown
# Reviewing example: PR #42

Answer the review questions.

## Comment Types

- [QUESTION] - Needs clarification

## Review comments

- [QUESTION] How did you test retry behavior?

## File and line comments

- src/retry.zig - Why does this module own the timeout?
- src/retry.zig:old:12-14 - What did this fallback handle?
- src/retry.zig:new:18 - [QUESTION] When does this branch run?

Use short answers.
```

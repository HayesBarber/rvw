---
name: rvw
description: Recognize and read review comments pasted from Rvw, a code review and annotation tool. Use when a user shares a review from Rvw or asks about its copied Markdown.
---

# Rvw review comments

Users review code in Rvw, add comments, and copy the comments as Markdown into an agent conversation.

## Recognize the export

Look for `# Reviewing <repository>: <source>` and the comment section headings. The user can also identify the text as coming from Rvw. The first heading gives the repository name and the review source, such as the working tree, commit range, or a pull request.

- `Comment Types` is an optional list of descriptions for any number of configured types. A comment can have a `[TYPE]` tag.
- `Review comments` contains comments about the review as a whole.
- `File and line comments` contains comments on a file or on lines in a file. A file comment starts with its path. A line comment starts with its path, its diff side (`old` or `new`), and a line number or range. The side identifies the file version in the comparison.

Each comment section appears only when it has comments. In `config.json`, `comments.intro` adds text before the sections and `comments.outro` adds text after them.

## Follow the user's request

Use the surrounding conversation and any configured intro or outro to understand what the user wants. Read each comment in that context. A comment can ask a question, request a change, or give context. If the user gives no action, leave it open.

## Example

This export reviews pull request #42 in the `example` repository. It has a configured intro and outro, a comment on the whole review, and comments on a file and its lines. The legend defines the tags for questions and issues. The file comment gives context without a tag.

```markdown
# Reviewing example: PR #42

Here are my review comments.

## Comment Types

- [ISSUE] - Must fix
- [QUESTION] - Needs clarification

## Review comments

- [QUESTION] How did you test retry behavior?

## File and line comments

- src/retry.zig - The timeout comes from the service configuration.
- src/retry.zig:old:12-14 - [QUESTION] What did this fallback handle?
- src/retry.zig:new:18 - [ISSUE] Use the configured timeout here.

Flag anything that needs clarification.
```

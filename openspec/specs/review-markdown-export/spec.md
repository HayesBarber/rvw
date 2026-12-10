# review-markdown-export Specification

## Purpose

Provide copied review comments in Markdown with enough location data to identify the file version and lines that each comment refers to.

## Requirements

### Requirement: Line comments identify the stored diff side

Each copied line comment MUST use `path:side:line` or `path:side:start-end` before ` - `. The side MUST be the stored `old` or `new` value. It identifies the file version, regardless of whether the line changed. The output MUST include the side with or without a comment type.

#### Scenario: Old side range with a type

- **WHEN** a user copies an old side comment on `src/example.zig`, lines 42 through 46, with type `ISSUE` and body `Check this range`
- **THEN** its list item is `- src/example.zig:old:42-46 - [ISSUE] Check this range`

#### Scenario: New side single line without a type

- **WHEN** a user copies a new side comment on `src/example.zig`, line 50, without a type and with body `Check this line`
- **THEN** its list item is `- src/example.zig:new:50 - Check this line`

#### Scenario: Old side single line and new side range

- **WHEN** a user copies an old side comment on `a.zig`, line 8, and a new side comment on `a.zig`, lines 10 through 12
- **THEN** their location prefixes are `- a.zig:old:8 - ` and `- a.zig:new:10-12 - `

#### Scenario: The same location occurs on both sides

- **WHEN** a user copies two comments with the same path and line numbers but different stored sides
- **THEN** both comments appear with their respective `old` and `new` sides between the path and line number

#### Scenario: Comment on an unchanged line

- **WHEN** a user copies a comment on an unchanged line in a diff
- **THEN** its location includes its stored `old` or `new` side
- **AND** the side identifies the file version without claiming that the line changed

#### Scenario: Comment on a file outside the changeset

- **WHEN** a user copies a line comment on `README.md`, line 6, from a file outside the changeset with stored side `new`
- **THEN** its location prefix is `- README.md:new:6 - `

### Requirement: Line comment content is preserved

The output MUST preserve each line comment's path, line numbers, optional type, and body. Equal start and end lines MUST produce one line number. Different start and end lines MUST produce a hyphenated range. Type escaping and continuation line indentation MUST remain unchanged.

#### Scenario: A type needs escaping and a body has multiple lines

- **WHEN** a user copies a new side comment on `a.zig`, line 7, with type `A[B]` and body `First` followed by a newline and `Second`
- **THEN** its Markdown is:

```markdown
- a.zig:new:7 - [A\[B\]] First
  Second
```

### Requirement: File and review comments have no side label

Copied file and review comments MUST retain their current format without an added diff side label.

#### Scenario: Copy mixed comment targets

- **WHEN** a user copies a file comment on `README.md` with body `File note` and an untyped review comment with body `Review note`
- **THEN** their list items are `- README.md - File note` and `- Review note`
- **AND** neither item receives a side label

### Requirement: Export structure and order are preserved

Side labels MUST NOT change comment order, section headings, the source heading, configured intro or outro text, or the comment type legend. The same comments and export settings MUST produce the same Markdown on repeated copies.

#### Scenario: Copy a configured review

- **WHEN** a user copies a review with review, file, and line comments, a source heading, intro and outro text, and type descriptions
- **THEN** all surrounding text and comment order remain unchanged
- **AND** only line comment locations receive side labels
- **AND** another copy with the same inputs produces the same Markdown

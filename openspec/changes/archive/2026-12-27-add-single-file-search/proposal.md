# Proposal

## Why

Reviewers need to find text in the file they are reading and continue the review at that location. [Issue #317](https://github.com/HayesBarber/rvw/issues/317) requests search within the open file.

## What Changes

- Add a Find in File bar above the file header in the diff pane.
- Match literal, case-sensitive text in the open file. For diffs, include collapsed context and removed lines.
- Add configurable actions to open the bar and move between matches. Keep the current search available in the diff pane after the bar closes.

## Capabilities

### New Capabilities

### Modified Capabilities

- `review-text-search` gains requirements for in-file matching, match navigation, and search state.

## Impact

The change affects the Zig search provider, review file loading, the request protocol, and the diff pane. Zig will reuse the existing literal matching logic where possible and search each side of the displayed snapshot. The viewer will use its parsed diff to order and count matches. The application action catalog, keymap, and keyboard documentation will cover the new actions. Codebase search keeps its current scope and actions.

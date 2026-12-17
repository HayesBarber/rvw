# Tasks

## 1. Comparison hunks

- [x] 1.1 Retain patch hunks and deletion ranges in the commit-based snapshot. Use those hunks with both file contents in Pierre. Verify with Zig and frontend tests for deleted files, edited renames, unusual paths, repeated lines, and context expansion. Commit the change with this checkbox.

## 2. Search provider

- [x] 2.1 Add bounded target search with the configured Git executable. Search deletion ranges from the same snapshot, and return complete matches with line numbers, sides, and UTF-16 spans. Verify with repository fixtures for local checkout differences, hidden files, repeated and removed matches, literal queries, Unicode, and partial results. Commit the change with this checkbox.

## 3. Search and navigation

- [x] 3.1 Route requests by review source and carry the match side through both transports and the search overlay. Open results at the selected line, identify removed results, and discard stale responses after successful reloads. Route both actions through the same search in commit-based reviews and document the action scopes. Verify equal results for both actions in commit-based reviews and distinct ignore behavior in working tree reviews. Run native and HTTP contract tests, frontend action and navigation tests, and successful and failed reload tests. Commit the change with this checkbox.

## 4. Integration

- [x] 4.1 Verify commit range, last-commit, pull request, and working tree search through the app with the checkout at a different revision where applicable. Check removed, renamed, unchanged, and ignored-file results at their destinations. Measure a selective and a capped query on a larger committed tree. Run `zig build test`, frontend lint, and strict OpenSpec validation. Commit this checkbox.

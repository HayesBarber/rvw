# Proposal

## Why

In a commit range review, the Files tree and file finder can show paths from the local checkout. Ordinary file reads can also show local text that differs from the target commit.

## What Changes

- Use the resolved target commit for the Files tree, both file finder modes, and ordinary file reads in commit range, last-commit, and pull request reviews.
- Keep deleted files and the base side of renames available in Changes.
- Use the same resolved comparison for browsing and diffs. Refresh both when a review reloads successfully.
- Keep the current browsing rules for working tree reviews.

This change covers the browsing part of [issue #326](https://github.com/HayesBarber/rvw/issues/326). Codebase text search is follow-up work.

## Capabilities

### New Capabilities

- `review-file-browsing` defines which paths and file contents a review shows.

### Modified Capabilities

- `review-worktree` clarifies how the selected root and the review source govern file trees and file reads.

## Impact

- Git review provider, Files tree, file finder, and review reload.
- File finder documentation and regression tests for range and working tree reviews.

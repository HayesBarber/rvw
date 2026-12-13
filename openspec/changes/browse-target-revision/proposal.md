# Proposal

## Why

In a commit range review, the Files tree and file finder can show paths from the local checkout. Ordinary file reads can also show local text that differs from the target commit.

## What Changes

- Use the resolved target commit for ordinary file reads in commit range, last-commit, and pull request reviews. Both file finder modes list the same committed paths in these reviews.
- Show the target tree in Files mode. Also show deletions and the old paths of renames where they appeared in the base tree, with a status that identifies each change. Let users open those changes from Files or Changes mode.
- Use the same resolved comparison for browsing and diffs. Refresh both when a review reloads successfully.
- In working tree reviews, list and read files from the local checkout. The default file finder lists tracked files and untracked files that Git does not ignore. The all-files finder also lists local ignored files.

This change covers the browsing part of [issue #326](https://github.com/HayesBarber/rvw/issues/326). Codebase text search is follow-up work. In that follow-up, searching local ignored files is available only in working tree reviews.

## Capabilities

### New Capabilities

- `review-file-browsing` defines which paths and file contents a review shows.

### Modified Capabilities

- `review-worktree` clarifies how the selected root and the review source govern file trees and file reads.

## Impact

- Git review provider, Files tree, file finder, and review reload.
- File finder documentation and regression tests for range and working tree reviews.

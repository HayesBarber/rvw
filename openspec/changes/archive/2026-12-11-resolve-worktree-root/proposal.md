# Proposal

## Why

Rvw rejects directories below a Git worktree root. Users must change to the root or give its path before they can open a review.

## What Changes

- Accept the current directory or a supplied directory anywhere in a Git worktree. Review the full worktree.
- Use the configured Git executable to find the root of a linked worktree, submodule, or nested repository.
- Keep the same canonical root during reload. Report an error if Git can no longer validate that root.
- Report distinct errors for a missing directory, a path that is a file, a directory outside a worktree, and an unavailable Git executable.

Source issue [#329](https://github.com/HayesBarber/rvw/issues/329).

## Capabilities

### New Capabilities

- `review-worktree` defines how Rvw selects a worktree and keeps it selected during a review.

### Modified Capabilities

## Impact

- CLI launch and app session creation for working tree, commit range, last-commit, and pull request reviews.
- Review providers for file trees, file reads, search, diffs, repository queries, and pull request operations.
- Review reload, error messages, and CLI usage documentation.

# Proposal

## Why

Users who copy a GitHub pull request link must extract its number before they can use `rvw pr`. If the worktree belongs to a fork, the same number can identify a different pull request on `origin`.

## What Changes

- Accept a positive pull request number or a GitHub pull request URL in `rvw pr`.
- Accept links to pull request tabs, commits, and comments.
- For a URL, fetch the pull request from the configured remote that matches the repository in the link. This lets users review an upstream pull request from a fork checkout.
- Keep `origin` as the fetch remote for a bare number. Update command help and README examples.

## Capabilities

### New Capabilities

### Modified Capabilities

- `review-cli` adds pull request URL input and selects a fetch remote by repository.

## Impact

The CLI, Git pull request resolver, and macOS launch and session code must carry the repository from the URL through review startup. The command uses the existing Git executable and the worktree selected by the current directory or `--directory`.

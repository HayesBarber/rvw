# Proposal

## Why

Users who copy a GitHub pull request link must extract its number before they can use `rvw pr`.

## What Changes

- Accept a positive pull request number or a GitHub pull request URL in `rvw pr`.
- Accept links to pull request tabs, commits, and comments.
- Extract the pull request number from the URL and use the same review path as for a bare number.
- Update command help and README examples.

## Capabilities

### New Capabilities

### Modified Capabilities

- `review-cli` accepts a GitHub pull request URL as input to `rvw pr`.

## Impact

The change affects public CLI argument parsing, help, and usage examples. The command fetches from `origin` in the worktree selected by the current directory or `--directory`.

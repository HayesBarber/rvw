# Proposal

## Why

Agents receive an empty stdout stream after a successful launch. They need the repository and comparison to identify the review.

## What Changes

- Print a launch summary to stdout when macOS accepts the request.
- Show the worktree root and both refs when available. Preserve the supplied ref names.
- Identify the source picker for interactive reviews.

## Capabilities

### New Capabilities

### Modified Capabilities

- `review-cli` adds a success summary for each launch mode.

## Impact

The change affects the Zig CLI, tests, and README. Scripts that expect empty stdout on success will receive text.

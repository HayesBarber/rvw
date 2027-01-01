# Proposal

## Why

A successful launch produces no stdout. A brief confirmation helps agents recognize that the user started a review and may send comments.

## What Changes

- Print a launch summary to stdout when macOS accepts the request.
- Show the worktree root and both refs when available. Preserve the supplied ref names.
- Identify the source picker for interactive reviews.

## Capabilities

### New Capabilities

### Modified Capabilities

- `review-cli` adds a success summary for each launch mode.

## Impact

The change affects the Zig CLI and its tests. Scripts that expect empty stdout on success will receive text.

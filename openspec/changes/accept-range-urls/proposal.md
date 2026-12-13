# Proposal

## Why

Users must copy both endpoints out of a GitHub compare link before they can open a range review. Accepting the link directly gives range reviews the same paste-from-browser workflow as pull request reviews.

## What Changes

- Accept HTTPS GitHub compare URLs in `-r` and `--range`.
- Extract the base and head and pass them to the current `BASE..HEAD` review path. Git resolves them in the selected worktree.
- Show the accepted URL form in root help and the README.

## Capabilities

### New Capabilities

### Modified Capabilities

- `review-cli` accepts GitHub compare URLs as range input.

## Impact

The change affects the public CLI, its tests, and the README. It uses the current Git range resolver and native app launch path.

# Design

## Context

`src/provider/diff/git.zig` resolves the comparison and reads changed file contents. `src/provider/review/git.zig` builds the file lists and ordinary file reader from the worktree for every source. `frontend/src/review/review-session.js` adds comparison paths to both repository file lists. See [the proposal](proposal.md) for the effect on browsing.

## Goals / Non-Goals

**Goals**

- Share one resolved comparison between the Git diff and file browsing providers.
- Use the existing file list and file read requests for both review sources.

**Non-Goals**

- Revision-aware text search and search-result navigation are follow-up work.

## Decisions

### Share the resolved Git comparison

Expose the resolved comparison from the Git diff provider to its owning review snapshot. If the comparison has a target commit, build the browsing state from that commit. If it has only a base commit, use the existing worktree providers. Pull requests use the same resolved comparison even though their public overview identifies the PR by number. A second revision lookup could resolve a branch to a different commit during session creation.

### List tree entries and read blobs on demand

Use the configured Git executable at the canonical repository root. Run `git ls-tree -r -z --full-tree` for the resolved target and retain each path, mode, and object ID. Use the output's NUL delimiters so spaces and newlines in names do not split paths. Return the same target paths for both file list requests.

Find a requested path in that list and read its blob by object ID with `git cat-file blob`. Use the existing Git content classification and size limit. Use tree modes to report symbolic links and submodules as unavailable content. If the path is absent, use the existing unknown-file response. Reading Git objects on demand avoids the disk use and cleanup of a temporary checkout.

### Use target membership in the Files tree and finder

For commit-based reviews, decorate the returned paths with change metadata where the path matches. Keep the complete diff list in Changes. During loading, avoid using an unverified selection or an arbitrary diff path as a Files entry. Apply this rule to both finder modes. For working tree reviews, continue to merge change paths with the local lists.

### Replace browsing state with the comparison

Build the browsing state before activating the replacement review. On successful reload, use the existing frontend reset path for file lists and cached file contents. If building the replacement fails, keep the active comparison and its browsing state. This also covers a reload of the same PR number with a new target commit.

## Risks / Trade-offs

- A large target tree increases the amount of metadata read at review start. Use the existing Git metadata output limit and return an error if the full list cannot be built.
- A deletion can share a path prefix with a target file. Build the Files tree from target paths to avoid conflicts between paths that refer to a file in one commit and a directory in the other.

## Migration Plan

Ship the provider and frontend changes together. The change uses the current request and response formats and requires no data migration.

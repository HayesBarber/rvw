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

### Add former paths to the Files tree

For commit-based reviews, start the Files tree and both finder modes with target paths. Decorate each path with matching change metadata. Add deleted paths and the previous paths of renames from the diff overview to the Files tree. Use the same change status as the diff. Keep one entry per change in Changes, and use target paths for both finder modes.

Keep the old path used for tree selection separate from the path used to request the diff. For a rename, use the diff's current path to load its content and to identify the change for comments and viewed state. This lets both tree entries open the same diff. If a former path conflicts with a target file or directory, keep the target entries in place and show a separate row in the nearest directory that can contain it. Give that row a distinct tree identity and show the former path in its label.

During loading, use paths from the active comparison for entries that have no target path. Do not use an unverified selection as a Files entry. For working tree reviews, continue to merge change paths with the local lists.

### Replace browsing state with the comparison

Build the browsing state before activating the replacement review. On successful reload, use the existing frontend reset path for file lists and cached file contents. If building the replacement fails, keep the active comparison and its browsing state. This also covers a reload of the same PR number with a new target commit.

## Risks / Trade-offs

- A large target tree increases the amount of metadata read at review start. Use the existing Git metadata output limit and return an error if the full list cannot be built.
- The tree stores a file or a directory at a given path. Use a separate row when a former path conflicts with a target path, and test both file-to-directory and directory-to-file changes.

## Migration Plan

Ship the provider and frontend changes together. The change uses the current request and response formats and requires no data migration.

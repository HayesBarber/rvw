# Design

## Context

The root command passes the `--range` value to the native app through the launch code. The app splits `BASE..HEAD` and asks Git to resolve each endpoint to a commit in the selected worktree. The `pr` command already validates the GitHub host and repository path before launch. See [the proposal](proposal.md).

## Goals / Non-Goals

Convert compare URLs to the existing range format at the public CLI boundary. For both URL separators, use the base commit as the first side of the diff and the head commit as the second side. Merge-base comparisons are a separate change.

## Decisions

### Reuse GitHub URL validation

Share the HTTPS authority and repository-path validation with the PR parser. Keep each command's route and target rules in that command so PR links to tabs and comments still work. Use the owner and repository path segments to validate the link format. The current directory or `--directory` selects the worktree.

### Normalize URL input before launch

Use the path after `/compare/` as the comparison expression so refs can contain slashes. Discard the query and fragment before parsing the expression. Split on a single literal two-dot or three-dot separator, then percent-decode each endpoint once. Reject empty endpoints, invalid escapes, control characters, and decoded endpoints that would make the resulting range ambiguous.

Pass `BASE..HEAD` to the same launch code used for a typed range. Forward a typed range as supplied. Git handles endpoint resolution and errors through the existing range path. Resolution uses commits and refs already available in the selected worktree.

## Risks / Trade-offs

The same ref name can point to different commits in a local worktree and on GitHub. Explain local resolution in the README. Verify the direct diff on diverged branches, where a merge-base diff would give a different result.

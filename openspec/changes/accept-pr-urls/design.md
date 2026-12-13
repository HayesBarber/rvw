# Design

## Context

The CLI resolves a commit range and passes it to the macOS app with the PR number. The session fetches the PR again at startup because its refs can change after the CLI fetch. Both calls currently use `origin`. See [the proposal](proposal.md) for the reason for the change.

## Goals / Non-Goals

- Carry the repository identity and PR number through both fetches.
- Use Git to select a configured fetch remote in the selected worktree. Keep direct fetches from arbitrary pasted URLs and clone creation outside this change.
- Keep numeric input for the development server and the review source picker.

## Decisions

### Read the number from a fixed path segment

Parse the argument as a number or an HTTPS URL on `github.com`. Validate the URL authority and the first four path segments. Read the number immediately after `pull` with the existing number parser. Ignore the rest of the path, the query, and the fragment. This allows links to new tabs without a list of tab names. Use the existing GitHub repository-name rules for the owner and repository. Accept the default HTTPS port and reject user information in pasted URLs.

### Match the repository against a fetch remote

Use the configured Git executable to enumerate remotes and read each remote's effective fetch URL. Reuse the GitHub remote parser from the pull request list provider in a shared utility. Compare owner and repository without regard to case. When more than one remote matches, prefer `origin`, then use the first matching remote in name order. This gives a stable selection and supports both HTTPS and SSH configurations. Fetch by the matched remote name to use its Git configuration and credentials. A bare number takes the existing `origin` path and needs no repository match.

### Pass the repository identity to the native session

Pass the normalized repository identity with the PR number in the internal app launch arguments. Extend the Swift launch parser and native bridge to pass that identity to Zig. Keep it in session-owned storage. Resolve the matching remote again at session startup so the review still targets the repository in the link if Git configuration changes between the two fetches. A range-only launch would lose the PR source and its startup refresh.

### Keep refs for different repositories separate

For a URL, use the normalized repository identity and PR number to choose a local ref namespace. Use a ref-safe representation of the identity. Keep the numbered `origin` namespace for existing numeric callers. Continue to fetch the head and merge refs atomically and calculate the range from the fetched refs.

## Risks / Trade-offs

- Two remotes can have PRs with the same number. Use separate ref namespaces and test both PRs in one worktree.
- The matched remote can change between CLI launch and session startup. Match again against the repository identity and report an error if there is no match.
- A malformed link can resemble a valid PR URL. Validate its authority and required path segments before accessing Git.

## Migration Plan

Ship the CLI and macOS app together so both use the same internal launch arguments. Existing numeric commands need no migration.

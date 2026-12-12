# Design

## Context

See the [proposal](proposal.md) for the reason for this change.

`src/util/repository.zig` already asks Git for the root. It requires the result to match the supplied directory. The diff provider uses that result. The file tree and file providers use the original path. Core uses the review provider's root for search, repository queries, and pull request actions.

The CLI resolves last-commit and pull request ranges before it launches the app. Session creation can also fetch pull request refs before it creates the diff provider. App reload creates a replacement session. The review provider also has a reload path that replaces its snapshot directly.

## Goals / Non-Goals

Use one canonical root for source resolution and provider setup at each entry point. Keep the current source semantics. Last-commit review pins the two commit IDs at launch. Pull request review fetches current refs for each session.

## Decisions

### Use Git to find the root

In `src/util/repository.zig`, check that the input exists and is a directory. Resolve symbolic links and run the configured executable with `-C <directory> rev-parse --show-toplevel`. Convert Git's result to a canonical directory path. Remove the output terminator and preserve whitespace in the path. Use the shared Git process helper for executable errors.

Git discovery supports linked worktrees, submodules, and nested worktrees. A manual search for `.git` would duplicate Git's discovery rules.

### Pass the selected root to all providers

Resolve the worktree in `src/main.zig` before source-specific commands and pass the root to the app. Also resolve the worktree in `Session.create` before any pull request fetch. This covers native and HTTP callers that supply a directory directly. Use the root for the diff, directory walk, Git-aware file tree, and filesystem file providers. Core can continue to pass the provider's root to search and repository requests.

Where provider entry points accept a directory directly, give them the same discovery behavior. Share their construction logic with callers that already have a validated root. Resolving the path only in the diff provider would leave the source resolver and file providers with a different path.

### Validate the saved root during reload

Give initial discovery and reload validation separate paths through the shared resolver. For reload, run Git at the saved canonical directory and require the canonical result to equal the saved root. Compare with the saved path even if that path now resolves through a symbolic link. Use this check in both `GitReviewProvider.reload` and the session replacement called by `SessionOwner.reload`. Check before source commands or pull request fetches.

Reusing initial discovery on reload could select a parent repository after Git metadata is removed. Save the root in owned storage and keep the existing replacement order. Publish a new snapshot or session only after it is complete.

## Risks / Trade-offs

- Git can return a valid parent root when metadata for a nested worktree is invalid. Test this with an initialized parent repository. Check that a failed pull request reload does not reach the fetch step and keeps the existing session.
- The CLI and app both validate the directory at their entry points. Normal CLI launch can therefore run root discovery in both processes. Each process uses its configured Git executable.

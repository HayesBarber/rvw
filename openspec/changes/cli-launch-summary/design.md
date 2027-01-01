# Design

## Context

All modes use openReview in src/cli/launch.zig. The CLI waits for /usr/bin/open. The app loads the comparison separately.

## Goals / Non-Goals

**Goals**

Give agents and terminal users the same summary. Use the canonical worktree root.

**Non-Goals**

Window readiness checks and additional Git queries are outside this change.

## Decisions

Print once after launch succeeds. Use a writer so tests can compare exact bytes without a GUI.
Use the range sent to the app. The existing URL parser decodes refs. Use the shared compactRevision helper to show seven characters for each generated commit ID. Include the PR number in the launch line. Keep explicit range endpoints in full.
Split supported ranges at the range operator. Preserve each endpoint. If the CLI cannot identify both endpoints, print the original range on a Range line. This keeps the app responsible for validation.

## Risks / Trade-offs

A successful launch can precede an app error. Document what the first line confirms.
If stdout fails, report the write error on stderr and retain launch success. A retry could open another window.

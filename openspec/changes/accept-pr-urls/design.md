# Design

## Context

The public CLI validates the PR number before it calls the launch code. The launch code and the app session fetch the PR refs from `origin`. See [the proposal](proposal.md) for the input change.

## Goals / Non-Goals

- Convert each accepted form to a PR number in the public CLI.
- Keep repository selection in the existing launch flow.

## Decisions

### Read the number from the PR path

Keep the existing positive decimal number parser. For a URL, validate the HTTPS authority and the `/OWNER/REPO/pull/NUMBER` path prefix. Accept the default HTTPS port and reject user information. Pass the segment immediately after `pull` to the number parser. Ignore later path segments, the query, and the fragment so the same parser accepts links to different PR tabs.

### Pass only the number to the existing launch code

Use the parsed number as the CLI launch source. The worktree selected by the current directory or `--directory` supplies `origin` for the fetch.

## Risks / Trade-offs

- A link can name a different repository from the selected worktree. PR numbers are specific to each repository, so the result depends on which PR has that number on `origin`. Explain the worktree requirement in CLI help and the README.

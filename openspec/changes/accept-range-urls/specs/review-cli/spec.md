# Spec Delta

## ADDED Requirements

### Requirement: Open a range review from a GitHub compare URL

The public `rvw` command SHALL accept HTTPS URLs on `github.com` with the path `/OWNER/REPO/compare/BASE...HEAD` or `/OWNER/REPO/compare/BASE..HEAD` for `-r` and `--range`. Rvw SHALL percent-decode each endpoint in the path, ignore the query and fragment, and use the result as `BASE..HEAD` in the selected worktree. A malformed or unsupported range URL SHALL cause a usage error with exit status 2 before Rvw accesses a worktree or opens the app.

#### Scenario: Review changes between release tags

- **WHEN** the user runs `rvw -r https://github.com/HayesBarber/rvw/compare/v3.0.0...v3.1.0` in a worktree with both tags
- **THEN** Rvw opens the same review as `rvw -r v3.0.0..v3.1.0` in that worktree.

#### Scenario: Review changes between commit hashes

- **WHEN** the user supplies a two-dot compare URL with full or uniquely abbreviated commit hashes to `--range`
- **THEN** Rvw compares the corresponding commits in the selected worktree.

#### Scenario: Compare diverged branches

- **WHEN** the user supplies a URL ending in `/compare/main...feature%2Ftopic?expand=1#files` and the selected worktree has the diverged branches `main` and `feature/topic`
- **THEN** Rvw opens the same review as `rvw --range main..feature/topic`, with the tip of `main` as the base.

#### Scenario: Use the worktree selected by the directory option

- **WHEN** the user supplies a valid compare URL with resolvable endpoints and passes `--directory repo/subdir`
- **THEN** Rvw resolves the endpoints in the worktree that contains `repo/subdir`.

#### Scenario: Report an unavailable endpoint

- **WHEN** the user supplies a valid compare URL and Git cannot resolve an endpoint in the selected worktree
- **THEN** Rvw reports the same review error as for the equivalent typed range.

#### Scenario: Reject an invalid compare URL

- **WHEN** the user supplies a range URL with a different host, a route other than `compare`, a missing endpoint, or an invalid percent escape in an endpoint
- **THEN** Rvw reports a usage error with exit status 2 before it accesses a worktree or opens the app.

# review-cli Specification

## Purpose

Users can select a review source and open Rvw from the command line.

## Requirements

### Requirement: Launch a review from the root command

The public `rvw` command SHALL open a worktree review by default. It SHALL accept at most one of `--interactive`, `--range`, and `--last-commit`, with their documented short forms.

#### Scenario: Open a worktree review from the current directory

- **WHEN** the user runs `rvw` in a Git worktree
- **THEN** Rvw opens the worktree review.

#### Scenario: Open the review source picker for a selected directory

- **WHEN** the user runs `rvw --directory repo -i`
- **THEN** Rvw opens the source picker for the worktree that contains `repo`.

#### Scenario: Reject conflicting review sources

- **WHEN** the user runs `rvw -i -r main..HEAD`
- **THEN** Rvw reports a usage error with exit status 2 before it opens the app.

### Requirement: Launch a pull request review from the pr command

`rvw pr TARGET` SHALL accept one positive decimal pull request number in the unsigned 32-bit range or an HTTPS URL on `github.com` with the path `/OWNER/REPO/pull/NUMBER`. For a URL, Rvw SHALL use the same number rules and ignore later path segments, the query, and the fragment. Rvw SHALL use the extracted number as if the user supplied it directly and fetch from `origin` in the selected worktree.

#### Scenario: Review a pull request in the current worktree

- **WHEN** the user runs `rvw pr 123` in a worktree with access to pull request 123 on `origin`
- **THEN** Rvw opens the review for pull request 123 from `origin` in that worktree.

#### Scenario: Review a pull request from its URL

- **WHEN** the user runs `rvw pr https://github.com/owner/repo/pull/123` in a worktree with access to pull request 123 on `origin`
- **THEN** Rvw opens the review for pull request 123 from `origin`.

#### Scenario: Review a pull request from a tab or comment link

- **WHEN** the user supplies a GitHub pull request URL that ends in `/pull/123/changes`, `/pull/123/commits`, or `/pull/123?tab=files#discussion_r42` in a worktree with access to pull request 123 on `origin`
- **THEN** Rvw opens the review for pull request 123.

#### Scenario: Use the current PR resolution in a fork checkout

- **WHEN** the user supplies a URL for upstream pull request 123 from a worktree whose `origin` points to a fork
- **THEN** Rvw resolves the review as `rvw pr 123` in that worktree.

#### Scenario: Show how to get help when the pull request number is missing

- **WHEN** the user runs `rvw pr` without `TARGET`
- **THEN** Rvw reports that `TARGET` is required, points to `rvw pr --help` on standard error, and exits with status 2.

#### Scenario: Reject an invalid pull request number

- **WHEN** the user supplies a number outside the accepted format or range, either by itself or in a pull request URL
- **THEN** Rvw reports a usage error and exits with status 2 before it accesses a worktree or opens the app.

#### Scenario: Reject an invalid pull request URL

- **WHEN** the user supplies a malformed URL, a URL for a host other than `github.com`, or a URL without the required pull request path
- **THEN** Rvw reports a usage error and exits with status 2 before it accesses a worktree or opens the app.

#### Scenario: Reject the former public option

- **WHEN** the user runs `rvw --pr 123`
- **THEN** Rvw reports a usage error with exit status 2.

### Requirement: Select the launch directory with a global option

The public CLI SHALL accept `--directory DIR` on the root command and before or after the `pr` subcommand name. The directory SHALL default to the current directory. The CLI SHALL require `--directory` for an explicit launch directory.

#### Scenario: Select a directory named pr

- **WHEN** the user runs `rvw --directory ./pr`
- **THEN** Rvw uses `./pr` as the directory for the root command.

#### Scenario: Review a pull request from a supplied subdirectory

- **WHEN** the user runs `rvw --directory repo/subdir pr 123` or `rvw pr 123 --directory repo/subdir` and the worktree has access to pull request 123
- **THEN** Rvw opens the pull request review for the full worktree that contains `repo/subdir`.

#### Scenario: Reject a bare directory argument

- **WHEN** the user runs `rvw ./repo` or `rvw pr 123 ./repo`
- **THEN** Rvw reports a usage error with exit status 2 before it opens the app.

### Requirement: Set the launch log level with a global option

The public CLI SHALL accept `--log-level LEVEL` on the root command and before or after the `pr` subcommand name. Rvw SHALL report invalid levels as usage errors before it opens the app.

#### Scenario: Set the log level for a pull request review

- **WHEN** the user runs `rvw --log-level debug pr 123` or `rvw pr 123 --log-level debug`
- **THEN** Rvw uses the `debug` log level for the review.

### Requirement: Show help and version without a review

The CLI SHALL show root usage for `-h` and `--help`, command usage for `rvw pr --help`, and the Rvw version for `-v` and `--version` on the root command. These invocations SHALL succeed without opening a review or requiring a Git worktree.

#### Scenario: Show pull request usage without a pull request number

- **WHEN** the user runs `rvw pr --help` outside a Git worktree
- **THEN** Rvw shows that the required argument accepts a number or a GitHub pull request URL, shows the global options, and exits with status 0.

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

### Requirement: Report a successful review launch

Rvw SHALL print one newline-terminated summary to stdout when macOS accepts the launch request. Rvw SHALL include the canonical worktree root even when a caller redirects stdout.

#### Scenario: Launch a range from a subdirectory

- **WHEN** an agent runs `rvw -r main..feature/login` in `/repo/src` and the launch succeeds
- **THEN** the agent receives these lines in order

```text
rvw: Launched review window
Repository: /repo
Base:       main
Target:     feature/login
```

#### Scenario: Preserve refs

- **WHEN** a user supplies a range or a GitHub compare URL
- **THEN** Rvw SHALL display the two supplied refs in full after URL decoding where applicable, including full commit IDs
- **AND** Rvw SHALL omit additional Git lookups for the summary

#### Scenario: Launch a generated range

- **WHEN** a pull request or last commit review launches
- **THEN** Rvw SHALL display the first seven characters of each generated commit ID
- **AND** for a pull request, Rvw SHALL append ` for PR #NUMBER` to the first line with the decimal pull request number

#### Scenario: Review local changes

- **WHEN** the default review launches
- **THEN** Rvw SHALL show HEAD as the base and Worktree as the target

#### Scenario: Select the source later

- **WHEN** the interactive picker launches
- **THEN** Rvw SHALL print only `rvw: Launched review source picker` and the Repository line

#### Scenario: Launch fails

- **WHEN** preparation or launch fails
- **THEN** Rvw SHALL omit the summary and return a nonzero exit code

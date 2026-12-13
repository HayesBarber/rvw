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

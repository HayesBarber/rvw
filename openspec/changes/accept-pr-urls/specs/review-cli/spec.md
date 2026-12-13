# Spec Delta

## MODIFIED Requirements

### Requirement: Launch a pull request review from the pr command

`rvw pr TARGET` SHALL accept one positive decimal pull request number in the unsigned 32-bit range or an HTTPS GitHub URL with the path `/OWNER/REPO/pull/NUMBER`. For a URL, Rvw SHALL use the same number rules and ignore later path segments, the query, and the fragment. Rvw SHALL fetch from `origin` for a bare number. For a URL, Rvw SHALL fetch from a configured fetch remote that matches the GitHub repository in the URL.

#### Scenario: Review a pull request in the current worktree

- **WHEN** the user runs `rvw pr 123` in a worktree with access to pull request 123 on `origin`
- **THEN** Rvw opens the review for pull request 123 from `origin` in that worktree.

#### Scenario: Review a pull request from its URL

- **WHEN** the user runs `rvw pr https://github.com/owner/repo/pull/123` in a worktree whose `origin` fetch URL is `git@github.com:Owner/Repo.git`
- **THEN** Rvw opens the review for pull request 123 from `origin`.

#### Scenario: Review a pull request from a tab or comment link

- **WHEN** the user supplies a matching GitHub pull request URL that ends in `/pull/123/changes`, `/pull/123/commits`, or `/pull/123?tab=files#discussion_r42`
- **THEN** Rvw opens the review for pull request 123.

#### Scenario: Review an upstream pull request from a fork checkout

- **WHEN** the user supplies a GitHub pull request URL for a repository whose fetch URL matches a remote named `upstream` in the worktree selected with `--directory`
- **AND** the worktree's `origin` is a fork with a pull request that has the same number
- **THEN** Rvw opens the upstream pull request in the selected worktree.

#### Scenario: Report that the selected worktree has no matching remote

- **WHEN** the user supplies a valid GitHub pull request URL and none of the selected worktree's configured fetch remotes match its repository
- **THEN** Rvw identifies the repository in the error, points to `--directory`, and exits with status 2 before it fetches or opens the app.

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

### Requirement: Show help and version without a review

The CLI SHALL show root usage for `-h` and `--help`, command usage for `rvw pr --help`, and the Rvw version for `-v` and `--version` on the root command. These invocations SHALL succeed without opening a review or requiring a Git worktree.

#### Scenario: Show pull request usage without a pull request number

- **WHEN** the user runs `rvw pr --help` outside a Git worktree
- **THEN** Rvw shows that the required argument accepts a number or a GitHub pull request URL, shows the global options, and exits with status 0.

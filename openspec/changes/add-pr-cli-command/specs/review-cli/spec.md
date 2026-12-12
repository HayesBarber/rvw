# Spec Delta

## Purpose

Users can select a review source and open Rvw from the command line.

## ADDED Requirements

### Requirement: Launch a review from the root command

The public `rvw` command SHALL open a worktree review by default. It SHALL accept one optional directory and at most one of `--interactive`, `--range`, and `--last-commit`, with their documented short forms. The directory SHALL default to the current directory.

#### Scenario: Open a worktree review from the current directory

- **WHEN** the user runs `rvw` in a Git worktree
- **THEN** Rvw opens the worktree review.

#### Scenario: Open the review source picker for a selected directory

- **WHEN** the user runs `rvw repo -i`
- **THEN** Rvw opens the source picker for the worktree that contains `repo`.

#### Scenario: Reject conflicting review sources

- **WHEN** the user runs `rvw -i -r main..HEAD`
- **THEN** Rvw reports a usage error with exit status 2 before it opens the app.

### Requirement: Launch a pull request review from the pr command

The public `rvw pr NUMBER [DIR]` command SHALL open a GitHub pull request review. It SHALL accept one positive decimal pull request number in the unsigned 32-bit range. The directory SHALL default to the current directory.

#### Scenario: Review a pull request in the current worktree

- **WHEN** the user runs `rvw pr 123` in a worktree with access to pull request 123
- **THEN** Rvw opens the review for pull request 123 in that worktree.

#### Scenario: Review a pull request from a supplied subdirectory

- **WHEN** the user runs `rvw pr 123 repo/subdir` and `repo` has access to pull request 123
- **THEN** Rvw opens the pull request review for the full worktree that contains `repo/subdir`.

#### Scenario: Reject an incomplete or invalid pull request command

- **WHEN** the user omits `NUMBER` or supplies a value outside the accepted format or range
- **THEN** Rvw reports a usage error with exit status 2 before it opens the app.

#### Scenario: Reject the former public option

- **WHEN** the user runs `rvw --pr 123`
- **THEN** Rvw reports a usage error with exit status 2.

### Requirement: Route a command name before a bare directory name

The public CLI SHALL give the registered name `pr` precedence over a bare directory argument. It SHALL accept a path that refers to a directory named `pr`.

#### Scenario: Select a directory named pr

- **WHEN** the user runs `rvw ./pr`
- **THEN** Rvw uses `./pr` as the directory for the root command.

### Requirement: Set the launch log level

The root command and `pr` command SHALL accept `--log-level LEVEL`. Rvw SHALL report invalid levels as usage errors before it opens the app.

#### Scenario: Set the log level for a pull request review

- **WHEN** the user runs `rvw pr 123 --log-level debug`
- **THEN** Rvw uses the `debug` log level for the review.

### Requirement: Show help and version without a review

The CLI SHALL show root usage for `-h` and `--help`, command usage for `rvw pr --help`, and the Rvw version for `-v` and `--version` on the root command. These invocations SHALL succeed without opening a review or requiring a Git worktree.

#### Scenario: Show pull request usage without a pull request number

- **WHEN** the user runs `rvw pr --help` outside a Git worktree
- **THEN** Rvw shows the required number and optional directory in the usage text and exits with status 0.

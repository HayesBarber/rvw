# Spec Delta

## Purpose

Users can select a review source and open Rvw from the command line.

## ADDED Requirements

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

The public `rvw pr NUMBER` command SHALL open a GitHub pull request review. It SHALL accept one positive decimal pull request number in the unsigned 32-bit range.

#### Scenario: Review a pull request in the current worktree

- **WHEN** the user runs `rvw pr 123` in a worktree with access to pull request 123
- **THEN** Rvw opens the review for pull request 123 in that worktree.

#### Scenario: Show brief usage when the pull request number is missing

- **WHEN** the user runs `rvw pr` without `NUMBER`
- **THEN** Rvw reports the missing number, shows `rvw pr NUMBER` in a brief usage message on standard error, and exits with status 2 before it opens the app.

#### Scenario: Reject an invalid pull request number

- **WHEN** the user supplies a value outside the accepted format or range
- **THEN** Rvw reports a usage error with exit status 2 before it opens the app.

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
- **THEN** Rvw shows the required number and the global options in the usage text and exits with status 0.

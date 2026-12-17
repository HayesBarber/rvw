# review-worktree Specification

## Purpose

Users can open a review from any directory in a Git worktree. The review uses the full worktree and keeps the same root during reload.

## Requirements

### Requirement: Select the worktree for the input directory

Rvw SHALL accept the root or any directory below it at CLI launch and app session creation. Rvw SHALL use the configured Git executable to find the worktree and use its canonical root.

#### Scenario: Start from the current directory

- **WHEN** the user runs `rvw` from a directory below the worktree root without a directory argument
- **THEN** Rvw opens a review at the root of that worktree

#### Scenario: Supply a directory

- **WHEN** the user supplies a root or a directory below it to the CLI or app
- **THEN** Rvw opens a review at the root of that worktree

#### Scenario: Open from a linked worktree

- **WHEN** the input directory is below the root of a linked worktree
- **THEN** Rvw uses the root of that linked worktree

#### Scenario: Open from a submodule or nested repository

- **WHEN** the input directory is in a checked-out submodule or a nested Git worktree
- **THEN** Rvw uses the worktree root that Git reports for that directory

#### Scenario: Open through a symbolic link

- **WHEN** the input path contains a symbolic link to a directory in a worktree
- **THEN** Rvw uses the canonical root of the worktree that contains the target directory

### Requirement: Use the same root for all review operations

Rvw SHALL use the selected root for file trees, file reads, search, diffs, repository queries, and pull request operations. Review paths SHALL be relative to that root. The review source selects the content for file trees, file reads, and text search. In commit-based reviews, text search uses the resolved target and the removed lines of the comparison.

#### Scenario: Access files outside the input directory

- **WHEN** a review opens from a subdirectory
- **THEN** file trees, file reads, search, and diffs can include paths outside that subdirectory, subject to the applicable filters and review source.

#### Scenario: Select a review source from a subdirectory

- **WHEN** the user starts a working tree, commit range, last-commit, or pull request review from a subdirectory
- **THEN** Rvw resolves the source and shows the same review as it does when started at the worktree root.

### Requirement: Keep the selected root on reload

Rvw SHALL validate the selected canonical root before a reload, including a reload that changes the review source. If Git cannot confirm the same root, Rvw SHALL report a reload error and keep the active review.

#### Scenario: The original input path is no longer available

- **WHEN** the input subdirectory or symbolic link is removed after the review opens and the selected root is still valid
- **THEN** Rvw reloads the review at the selected root

#### Scenario: Git reports a parent worktree

- **WHEN** Git metadata for the selected worktree is removed or becomes invalid and Git reports a parent worktree during reload
- **THEN** Rvw reports a reload error before it resolves the review source and keeps the active review

#### Scenario: Git reports no worktree

- **WHEN** the user reloads a review and Git reports no worktree for the selected root
- **THEN** Rvw reports a reload error and keeps the active review

### Requirement: Identify why a directory cannot open a review

Rvw SHALL report distinct errors for a missing path, a path that is not a directory, a directory outside a Git worktree, and an unavailable configured Git executable.

#### Scenario: Missing path

- **WHEN** the input path does not exist
- **THEN** Rvw reports that the path is missing

#### Scenario: Input is a file

- **WHEN** the input path identifies a file
- **THEN** Rvw reports that the input path must be a directory

#### Scenario: Directory is outside a worktree

- **WHEN** the input is a directory that Git does not identify as part of a worktree
- **THEN** Rvw reports that the directory must be in a Git worktree

#### Scenario: Configured Git is unavailable

- **WHEN** Rvw cannot start the configured Git executable for a valid input directory
- **THEN** Rvw reports that Git is unavailable

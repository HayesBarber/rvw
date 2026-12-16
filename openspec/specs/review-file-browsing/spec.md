# review-file-browsing Specification

## Purpose

Users can browse the file paths and contents that belong to their active review source.

## Requirements

### Requirement: List paths from the target commit

In commit range, last-commit, and pull request reviews, the Files tree and both file finder modes SHALL list paths from the resolved target commit.

#### Scenario: Browse a target that is absent from the checkout

- **WHEN** the checkout is on the base branch and the target commit adds a file
- **THEN** the added file is available in the Files tree and both file finder modes.

#### Scenario: Exclude paths absent from the target

- **WHEN** the checkout contains an unrelated tracked, untracked, or ignored file that is absent from the target commit
- **THEN** the Files tree and both file finder modes omit that file.

#### Scenario: Include a committed path that local rules ignore

- **WHEN** local ignore rules match a file in the target commit
- **THEN** both file finder modes include the file.

### Requirement: Find deleted files in a commit-based review

In commit range, last-commit, and pull request reviews, the Files tree and both finder modes SHALL also list deleted files from the comparison. Each entry SHALL open the deletion diff, which is also available in Changes.

#### Scenario: Open a deleted file

- **WHEN** the target commit deletes a file
- **THEN** the Files tree shows the file as deleted in its former directory, even if that directory is absent from the target
- **AND** selecting it opens the deletion diff with the base-side content
- **AND** both file finder modes match the deleted path and open the same diff.

#### Scenario: A deleted file path conflicts with a target path

- **WHEN** a deleted path would conflict with a target file or directory in the Files tree
- **THEN** target paths stay in their places and the tree shows a separate deletion entry in the nearest directory that can contain it
- **AND** the entry identifies the deleted path and opens its comparison diff
- **AND** both file finder modes match the original deleted path.

### Requirement: Find renamed files at their new paths

In commit range, last-commit, and pull request reviews, the Files tree and both file finder modes SHALL list each renamed file once at its new path. Both finders SHALL match the entry by its new path only. Selecting the entry SHALL open the rename diff.

#### Scenario: Find a file moved to a different directory

- **WHEN** the comparison shows a file renamed to a different directory
- **THEN** the Files tree shows one entry for that file at its new path and marks it as renamed
- **AND** both file finder modes match the new path of the renamed file.

### Requirement: Read ordinary files from the target commit

In commit range, last-commit, and pull request reviews, ordinary file reads SHALL use the same resolved target commit as the comparison. Rvw SHALL report unavailable content for paths it cannot read from that commit.

#### Scenario: Open a file unchanged by the comparison

- **WHEN** a file is unchanged between the comparison endpoints and the checkout has different text or no copy of the file
- **THEN** opening the file shows its target-commit text.

#### Scenario: Request a path absent from the target

- **WHEN** an ordinary file read requests a path absent from the target commit
- **THEN** Rvw reports the path as unavailable even if the checkout contains the path.

#### Scenario: The target reference moves during a review

- **WHEN** a branch used as the target moves after the review opens
- **THEN** file lists and reads continue to use the target commit resolved for the active comparison.

#### Scenario: Reload to a different comparison

- **WHEN** a successful reload selects a different target commit
- **THEN** the Files tree, both file finder modes, and ordinary file reads use the new target commit with the new comparison.

### Requirement: Browse files in a working tree review

In working tree reviews, browsing and ordinary file reads SHALL use the local worktree. The default file finder SHALL use the existing Git ignore rules, and the all-files finder SHALL include local ignored files.

#### Scenario: Open a local file

- **WHEN** a working tree review contains an untracked file that Git does not ignore
- **THEN** both finder modes list the file and opening it shows its local contents.

#### Scenario: Find a local ignored file

- **WHEN** Git ignores an untracked file in a working tree review
- **THEN** the all-files finder lists the file and the default finder omits it.

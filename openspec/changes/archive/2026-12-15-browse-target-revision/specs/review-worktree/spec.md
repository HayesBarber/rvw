# Spec Delta

## MODIFIED Requirements

### Requirement: Use the same root for all review operations

Rvw SHALL use the selected root for file trees, file reads, search, diffs, repository queries, and pull request operations. Review paths SHALL be relative to that root. For file trees and file reads, the review source determines whether Rvw uses the worktree or the resolved target commit in its repository.

#### Scenario: Access files outside the input directory

- **WHEN** a review opens from a subdirectory
- **THEN** file trees, file reads, search, and diffs can include paths outside that subdirectory, subject to the applicable filters and review source.

#### Scenario: Select a review source from a subdirectory

- **WHEN** the user starts a working tree, commit range, last-commit, or pull request review from a subdirectory
- **THEN** Rvw resolves the source and shows the same review as it does when started at the worktree root.

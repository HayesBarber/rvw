# Spec Delta

## MODIFIED Requirements

### Requirement: Use the same root for all review operations

Rvw SHALL use the selected root for file trees, file reads, search, diffs, repository queries, and pull request operations. Review paths SHALL be relative to that root. The review source selects the content for file trees, file reads, and text search. In commit-based reviews, text search uses the resolved target and the removed lines of the comparison.

#### Scenario: Access files outside the input directory

- **WHEN** a review opens from a subdirectory
- **THEN** file trees, file reads, search, and diffs can include paths outside that subdirectory, subject to the applicable filters and review source.

#### Scenario: Select a review source from a subdirectory

- **WHEN** the user starts a working tree, commit range, last-commit, or pull request review from a subdirectory
- **THEN** Rvw resolves the source and shows the same review as it does when started at the worktree root.

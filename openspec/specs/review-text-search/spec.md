# review-text-search Specification

## Purpose

Users can search text in their active review and open a result at its location.

## Requirements

### Requirement: Search the resolved target commit

In commit range, last-commit, and pull request reviews, Rvw SHALL search text from the resolved target commit. Search SHALL include unchanged files and committed hidden or ignored paths. Rvw SHALL match literal text with case sensitivity.

#### Scenario: Search a comparison from another checkout

- **WHEN** the user searches a comparison while the checkout is on another branch or has local edits
- **THEN** the results include matching target text, including text in unchanged files
- **AND** the results exclude text from unrelated local files or edits.

#### Scenario: Search a committed hidden path

- **WHEN** matching text is in a committed hidden file and a local ignore rule matches the path
- **THEN** search includes the match.

### Requirement: Find removed lines in the comparison

In commit-based reviews, Rvw SHALL include matches on lines that the comparison shows as removed. Rvw SHALL report a line that survives the comparison once at its target location. Separate matching lines SHALL remain separate results even if their text is identical.

#### Scenario: Find matching text in a deleted file

- **WHEN** a deleted file contains matching text
- **THEN** search shows the match at the deleted path and its base line number.

#### Scenario: Find matching text in a renamed and edited file

- **WHEN** a matching line survives a rename and another matching line is removed
- **THEN** the surviving line appears once at the new path and its target line number
- **AND** the removed line appears as a base-side match for the renamed file.

#### Scenario: Find identical text at separate locations

- **WHEN** the comparison removes one matching line and retains a different line with the same text
- **THEN** search shows both locations.

### Requirement: Open search matches at their locations

Rvw SHALL identify removed matches in the results. Selecting a result in a commit-based review SHALL open its file and line when the viewer supports the content. For a changed file, Rvw SHALL select the line on the matching side of the diff.

#### Scenario: Open a removed line in a rename diff

- **WHEN** the user selects a removed match from a renamed file
- **THEN** Rvw opens the rename diff at the base line of the match.

#### Scenario: Open a target match outside the visible diff context

- **WHEN** the user selects a target match on a line that the diff has collapsed
- **THEN** Rvw reveals and selects that target line.

#### Scenario: Open a match in an unchanged file

- **WHEN** the user selects a match from a file unchanged by the comparison
- **THEN** Rvw opens the target file at the matching line.

#### Scenario: Open a result whose content is unavailable

- **WHEN** the user selects a match whose file exceeds the viewer's supported size
- **THEN** Rvw reports that the content is unavailable.

### Requirement: Keep search tied to the active comparison

Rvw SHALL use the same resolved comparison for search and diff display. A successful reload SHALL replace the search scope and discard results from the previous comparison. A failed reload SHALL keep the previous search scope.

#### Scenario: Search after a target reference moves

- **WHEN** the target branch moves while a commit range review is open
- **THEN** search continues to use the resolved target of the active review until a successful reload.

#### Scenario: A search finishes during a review change

- **WHEN** the user reloads or changes the review source successfully while a search is in progress
- **THEN** Rvw omits results from the previous review.

### Requirement: Provide both search actions for every review source

Rvw SHALL provide the default search action and the search action that includes ignored files in every review. In commit-based reviews, both actions SHALL search the same comparison. In working tree reviews, both actions SHALL search the local working tree, and only the including-ignored action SHALL include ignored local files.

#### Scenario: Search an ignored local file

- **WHEN** a working tree review contains matching text in an ignored local file
- **THEN** search including ignored files finds it and the default search omits it.

#### Scenario: Use both search actions in a commit-based review

- **WHEN** the user runs the same query from each search action in a commit-based review
- **THEN** both actions open the same comparison search and return the same matches
- **AND** both actions omit ignored local files that are absent from the comparison.

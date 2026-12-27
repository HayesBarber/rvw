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

### Requirement: Open Find in File

Rvw SHALL provide a configurable action that opens Find in File for the displayed text file from either review pane. The action SHALL focus the search field. The bar SHALL appear above the file header and stay visible while the file scrolls.

#### Scenario: Open search from the file tree

- **WHEN** the file tree has focus and the user runs Find in File
- **THEN** the bar opens for the file displayed in the diff pane
- **AND** text entered by the user goes into the search field.

#### Scenario: Try to search unavailable content

- **WHEN** the diff pane has no file, is loading, or cannot display text
- **THEN** Find in File does not open.

#### Scenario: Review the file while the bar is open

- **WHEN** the user scrolls the file or clicks a line while the search bar is open
- **THEN** the bar stays visible and the diff pane responds to the input.

### Requirement: Match text in the displayed file

Rvw SHALL update matches as the query changes. It SHALL find each non-overlapping occurrence of the literal, case-sensitive query within a source line. Zig SHALL match each available side of the displayed snapshot. The viewer SHALL use its parsed diff to include all target matches and only removed base matches. It SHALL count text on surviving lines once at the target location.

#### Scenario: Find repeated text on one line

- **WHEN** a source line contains `Alpha Alpha alpha` and the user enters `Alpha`
- **THEN** Rvw reports two matches at distinct positions on that line.

#### Scenario: Find a removed line and a surviving line

- **WHEN** the same text occurs on a removed line and on a different line in collapsed unchanged context
- **THEN** Rvw reports the removed occurrence on the base side and the surviving occurrence on the target side.

#### Scenario: Search a deleted file

- **WHEN** the user searches a deleted file
- **THEN** Rvw reports matches at their base locations.

### Requirement: Move between matches in the displayed file

Rvw SHALL provide configurable next-match and previous-match actions for the diff pane. It SHALL move through matches in source order for a text file and in diff order for a diff. It SHALL wrap in both directions, reveal the active occurrence, move the diff cursor to its line and side, and distinguish the active occurrence visually. The open bar SHALL show the active position and total count.

#### Scenario: Enter or edit a query

- **WHEN** a non-empty query changes and has matches
- **THEN** Rvw selects the first match on or after the diff cursor row
- **AND** Rvw selects the first match in the file if there is no match on or after that row.

#### Scenario: Navigate from the search field

- **WHEN** the search field has focus and the user presses Enter or Shift+Enter
- **THEN** Rvw moves to the next or previous match, respectively
- **AND** focus stays in the search field.

#### Scenario: Reveal a match in collapsed context

- **WHEN** the active match is on a collapsed line
- **THEN** Rvw reveals that line and moves the diff cursor to its location.

#### Scenario: Navigate with no matches

- **WHEN** the query has no matches
- **THEN** the bar shows that there are no matches
- **AND** either navigation action leaves the diff cursor in place.

### Requirement: Keep the search for the displayed file

Rvw SHALL keep the query and active match when the user closes the bar. It SHALL return focus to the diff pane and allow match navigation there. Reopening the bar SHALL show the same query and match. Clearing the field SHALL remove the query and matches. Opening another file or successfully reloading or replacing the review SHALL end the search.

#### Scenario: Continue searching after the bar closes

- **WHEN** the user presses Escape or clicks Close
- **THEN** Rvw hides the bar and returns focus to the diff pane without moving the diff cursor
- **AND** the next-match and previous-match actions still navigate the same query.

#### Scenario: Open a different file and return

- **WHEN** the user opens a different file and later returns to the first file
- **THEN** Find in File opens with an empty query.

#### Scenario: Reload the review with the same file open

- **WHEN** the review reloads successfully and opens the same path
- **THEN** Find in File opens with an empty query.

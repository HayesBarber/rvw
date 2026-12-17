# Proposal

## Why

In a commit-based review, text search can miss reviewed code or find unrelated local code because it searches the working tree. Search must use the same comparison as the file tree, file contents, and diff. See [issue #326](https://github.com/HayesBarber/rvw/issues/326).

## What Changes

- Search the resolved target commit in commit range, last-commit, and pull request reviews. Include unchanged files and committed hidden or ignored paths.
- Include matches on lines that the comparison shows as removed. Show a line that survives the comparison once, at its target location.
- Open each match at its file and line on the correct side of the comparison.
- Keep both search actions available. In commit-based reviews, both actions search the same comparison. In working tree reviews, keep both existing ripgrep modes.

## Capabilities

### New Capabilities

- `review-text-search` defines the search scope and result navigation for each review source.

### Modified Capabilities

- `review-worktree` specifies that the review source selects the content to search within the same repository.

## Impact

The review provider, text search providers, native and HTTP response contract, search overlay, and diff navigation are affected. Git is already a dependency. The search action documentation will describe the two review scopes.

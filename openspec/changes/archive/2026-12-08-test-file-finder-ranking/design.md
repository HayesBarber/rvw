# Design

## Context

See `proposal.md` for the reason for this change. `FileFinder.jsx` calls `fuzzyFind` to filter and sort repository paths. Existing action tests check navigation and activation. The frontend uses `node:test` and `node:assert/strict`.

## Goals / Non-Goals

**Goals:**
- Test the exported matching functions with fixed inputs and expected results.
- Keep assertions independent of internal score values.

**Non-Goals:**
- Change the matching algorithm or user interface.
- Add a test framework or browser test setup.

## Decisions

### Use the existing Node test runner

Add `frontend/src/utils/fuzzy.test.js` beside the matching module. Import `fuzzyScore` and `fuzzyFind` directly. A browser test would add setup without improving checks of these functions.

### Check result order and filtering

Use fixed path lists to check filename priority, exact matches, prefixes, substrings, and separated-character matches. Check case handling, spaces around queries, empty queries, unmatched paths, and equal scores. Include empty path lists and check that sorting preserves the input list.

Assert result lists, relative score order where useful, and `null` for an unmatched score. Exact score assertions would bind tests to internal weights.

## Risks / Trade-offs

- A fixture can match more than one rule. Use distinct filenames and directories to isolate each expected order.
- Unit tests do not check rendering. Existing finder action tests provide separate checks for navigation and activation.

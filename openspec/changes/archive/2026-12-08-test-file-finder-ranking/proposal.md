# Proposal

## Why

File finder ranking has no direct tests. Tests will detect changes that produce incorrect filtering or result order.

## What Changes

- Add tests for filename priority and match order.
- Check case handling and spaces around queries.
- Check empty queries, unmatched paths, and equal scores.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. This change tests existing behavior. Set `skip_specs: true` in the change metadata, as required by the CLI for changes with no spec updates.

## Impact

- Add `frontend/src/utils/fuzzy.test.js`.
- Use the existing Node test runner.
- Run the focused tests, frontend tests, and frontend lint check.

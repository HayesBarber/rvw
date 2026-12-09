# Tasks

## 1. Matching tests

- [x] 1.1 Add tests for filename priority and exact, prefix, substring, and separated-character match order. Verify with `node --test frontend/src/utils/fuzzy.test.js`.
- [x] 1.2 Add tests for case handling, query spaces, empty inputs, unmatched paths, equal scores, and input preservation. Verify with `node --test frontend/src/utils/fuzzy.test.js`.

## 2. Integration checks

- [x] 2.1 Run `npm test --prefix frontend` and `npm run lint --prefix frontend`.
- [x] 2.2 Run `openspec validate test-file-finder-ranking --strict`.

# Tasks

## 1. Find occurrences in loaded content

- [ ] 1.1 Implement file and diff matching with source locations and occurrence offsets. Test literal case-sensitive matching, repeated occurrences, file boundaries, collapsed context, replacement blocks, renames, and deleted files. Run the matcher tests and commit the change with this checkbox checked.

## 2. Connect actions and the search bar

- [ ] 2.1 Register the three actions and route them through the global and diff pane adapters. Add the default bindings and preserve existing user bindings when new defaults conflict. Document the defaults and scopes. Run the catalog, dispatcher, configuration, and keymap reference tests and commit the change with this checkbox checked.
- [ ] 2.2 Add the fixed search row and store the search with the displayed file. Connect the input and buttons to the match actions. Test initial selection, counts, wrapping, empty results, focus restoration, and search reset after a file change. Run the frontend tests and commit the change with this checkbox checked.

## 3. Reveal and mark matches

- [ ] 3.1 Connect the active match to side-aware line navigation and range highlighting. Test reuse of collapsed context and stale navigation guards. Verify in the macOS app that the active occurrence is visible for wrapped lines, long unwrapped lines, and repeated text across syntax tokens. Run the diff navigation and renderer tests and commit the change with this checkbox checked.

## 4. Verify the search in a review

- [ ] 4.1 In the macOS app, open search from each pane, type a query, navigate while editing, close the bar, continue with `n` and `N`, and add a comment at a match. Check Command+F, text composition, review reload, and the existing codebase search overlay. Run `npm run lint --prefix frontend`, `npm run build --prefix frontend`, and `zig build test`. Commit this checkbox after verification.

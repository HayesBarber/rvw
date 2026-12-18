# Tasks

## 1. Share file snapshots and hunks

- [x] 1.1 Add session-scoped IDs for loaded text snapshots and retain them for cached file views. Test that a second read of an edited working-tree file gets a distinct ID and that review replacement rejects old IDs. Run the backend file, protocol, and session tests. Commit the change with this checkbox checked.
- [x] 1.2 Supply canonical working-tree hunks from the captured old and new text. Have the viewer consume the backend patch used to derive deletion ranges and preserve the existing commit patch path. Test replacement blocks with repeated text, renames, one-sided changes, and equal text. Run the Zig diff and frontend file-cache tests. Commit the change with this checkbox checked.

## 2. Search the snapshot in Zig

- [x] 2.1 Extract the literal span matcher and reuse it in commit search and single-file search. Use the shared patch to order matching lines and identify removed lines. Test case sensitivity, UTF-16 offsets, repeated occurrences, collapsed context, replacement rows, renames, and deleted files. Run the Zig search tests, including the existing codebase search tests. Commit the change with this checkbox checked.
- [x] 2.2 Expose single-file search through the session-scoped request protocol, native bridge, and development HTTP transport. Test that an edit on disk leaves results for an existing snapshot intact and that a new view gets results for its own snapshot. Test stale session IDs and the full count for dense results. Run the Zig protocol and transport tests. Commit the change with this checkbox checked.

## 3. Connect actions and the search bar

- [x] 3.1 Register the three actions and route them through the global and diff pane adapters. Add the default bindings and preserve existing user bindings when new defaults conflict. Document the defaults and scopes. Run the catalog, dispatcher, configuration, and keymap reference tests. Commit the change with this checkbox checked.
- [x] 3.2 Add the fixed search row and request matches for the displayed file snapshot. Connect the input and buttons to the match actions. Test initial selection, counts, wrapping, empty results, focus restoration, search reset, and replies that arrive after a query or file change. Run the frontend tests. Commit the change with this checkbox checked.

## 4. Reveal and mark matches

- [x] 4.1 Connect the active match to side-aware line navigation and range highlighting. Test reuse of collapsed context and stale navigation guards. Verify in the macOS app that the active occurrence is visible for wrapped lines, long unwrapped lines, and repeated text across syntax tokens. Run the diff navigation and renderer tests. Commit the change with this checkbox checked.

## 5. Verify the search in a review

- [x] 5.1 In the macOS app, open search from each pane, type a query, navigate while editing, close the bar, continue with `n` and `N`, and add a comment at a match. Check Command+F, text composition, review reload, and the existing codebase search overlay. Run `npm run lint --prefix frontend`, `npm run build --prefix frontend`, and `zig build test`. Commit this checkbox after verification.

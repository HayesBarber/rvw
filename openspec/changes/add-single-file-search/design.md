# Design

## Context

The action dispatcher gives the active overlay exclusive access to actions. In the workspace, the dispatcher checks the focused surface and then the global handlers. Action scopes control binding conflicts.

The Zig review provider stores the text of changed files. It supplies Git hunks and deleted line ranges for commit comparisons. The frontend currently derives working-tree hunks from the old and new text. The file provider reads ordinary working-tree files on demand. The existing line navigation can reveal collapsed context and place the review cursor on either side.

## Goals / Non-Goals

**Goals**

- Use the existing catalog, dispatcher, and diff pane action adapter.
- Match text in Zig using the same file snapshot and diff hunks as the viewer.
- Reuse literal matching from commit search and use the existing review cursor for line navigation.
- Keep query input, match navigation, and review focus independent of the bar's visibility.

**Non-Goals**

- Regular expressions, cross-file results, and persistent search history are outside this change.

## Decisions

### Route the actions through the existing scopes

| Action | Catalog scope and handler | Default normal keys |
| --- | --- | --- |
| `file_search.open` | Global handler calls the registered diff pane adapter for the displayed file. | `/`, `<D-f>` |
| `file_search.next` | `diff_pane`. The diff pane adapter advances the active match. | `n` |
| `file_search.previous` | `diff_pane`. The diff pane adapter moves back one match. | `N` |

The global open action works when the file tree has focus. The dispatcher already gives a modal overlay priority. The next and previous actions accept the existing normal-mode count and wrap through the match list. Each action is available through the existing configuration, command line, and keymap reference.

### Keep the bar in the diff pane

Render the bar as a row above the scroll region that contains the file header and code. Let the scroll region fill the space below the bar. Keep the bar outside the renderer and the overlay registry so the file can scroll and receive focus while the bar is open. This avoids the focus trap and exclusive action routing of the codebase search dialog.

Give the input an accessible name and announce the match position and count. Use native buttons for Previous Match, Next Match, and Close. Keep text editing and IME composition on the normal input path. Enter and Shift+Enter in the input invoke the same navigation actions as the buttons and keep focus in the field. Escape closes the bar from its controls. Close returns focus to the diff pane without scrolling it.

### Use one file snapshot for search and display

Return a session-scoped snapshot ID with each readable file response. Let the ID refer to the immutable bytes already owned by the review or file provider. Distinguish successive reads of the same ordinary working-tree path, which can return different bytes. Reuse existing storage without copying file text for each query. Keep the ID valid while the corresponding file response can be shown from the viewer cache. Release snapshot references with the review session.

For a two-sided diff with text changes, supply canonical hunk data from Zig. Keep the existing commit patch path. For a working-tree diff, generate the patch once from the old and new bytes captured by the review. Use the configured Git executable and the existing patch path where possible. Git can compare temporary copies of the captured bytes without reading the live file again. Cover equal text and one-sided changes with explicit empty or whole-side layouts. Use the same patch data to derive base deletion ranges and split-row positions in Zig and to render the diff in the viewer.

For working-tree comparisons, write the two captured versions to a private directory in the system temporary directory. Use an absolute `TMPDIR` or fall back to `/tmp`. Remove the directory before returning the Git result, including on failure. Block cancellation during cleanup and report deletion failures. A forced exit can interrupt cleanup.

At startup, check the temporary directory for private directories with the exact Rvw diff name format. Skip symbolic links and active comparisons. Hold an exclusive lock while removing abandoned source copies. Skip directories with a different owner, unexpected contents, or no source copies. Remove only the known files and their empty directory. A review reload does not repeat the check.

### Match and order occurrences in Zig

Add a single-file search operation to the existing session-scoped request protocol. Accept a snapshot ID and query. Resolve the ID in the active session and reject IDs that the session does not own. Run the matcher on the snapshot's source text. A query does not open the live path, run a repository search, or regenerate the patch.

The session supplies all search providers through `TextSearchProvider`. The scope determines the input and result types at compile time. File search takes the loaded snapshot and returns every occurrence. Repository search takes a directory and retains its result limits.

Share the literal span logic and UTF-16 offset conversion with commit search. Use the same patch iterator to identify deleted lines and order matches. Search all target lines and only the base lines in deletion ranges. For a deleted file, use the entire base side. For a plain file, use source order. For a diff, return matches in split-row order, with the base side first on the same row. Order occurrences on a line from left to right.

Return ordered groups with side, source line number, and UTF-16 spans. Include the total occurrence count. The viewer already has the line text and path. Keep response data request-owned and verify a dense query at the supported file size so the viewer can navigate every match and report the full count.

### Keep the search state with the displayed file

The diff pane keeps the query, results, active match, and bar visibility. It sends a request when the query changes and uses source locations to select the first result on or after the diff cursor row. Use the existing search request pattern to ignore responses for earlier queries, file snapshots, and review sessions. An empty query clears the results. A successful review replacement reloads the document and clears the search. Closing the bar keeps the search state and result navigation for the current file.

### Reveal and mark the active occurrence

Reuse the existing side-aware line reveal and virtual layout handling. Pass the match side and line explicitly. Keep DOM focus handling at the caller so a match can scroll into view while the search field keeps focus. Mark the active occurrence separately from the line selection used for comments.

After the renderer lays out the active line, locate its source text using the line and side. Map the offsets across syntax token text nodes to a DOM range. Use the range bounds to draw the active highlight without changing the renderer's syntax markup. Refresh the highlight after a renderer update, wrap change, or virtual row replacement. When wrapping is off, reveal the active occurrence horizontally as well. Discard pending reveal or highlight work when the active match or loaded file changes.

## Risks / Trade-offs

- **Virtual rows and syntax tokens.** Test two matches on one row, a match across token boundaries, wrapped text, and a match outside the horizontal viewport. Verify the range and cursor still identify the same occurrence after a render.
- **Diff alignment.** Test replacement blocks, deletions, renames, and collapsed context before and after a hunk. Include repeated lines with more than one possible alignment. Check that search uses the same deletion ranges and row order as the rendered patch.
- **Snapshot lifetime.** Test a working-tree edit after the file opens. The existing snapshot must return its original matches. A newly loaded version must return its own matches. Test that review replacement rejects old snapshot IDs and that late responses cannot move the cursor in a different file.
- **Bar height and focus.** Verify that opening and closing the bar keeps the renderer mounted and preserves the current line. Check in the macOS app that Command+F reaches the action and that Escape and text composition behave in the search field.

## Migration Plan

The change uses the current configuration format. The normal keymap compiler checks the merged bindings for duplicates and ambiguous prefixes.

# Design

## Context

The action dispatcher gives the active overlay exclusive access to actions. In the workspace, the dispatcher checks the focused surface and then the global handlers. Action scopes control binding conflicts.

The diff pane has the full text and parsed hunks for changed files. It has the loaded source text for ordinary files. The renderer shows only part of that content at a time. The existing line navigation can reveal collapsed context and place the review cursor on either side.

## Goals / Non-Goals

**Goals**

- Use the existing catalog, dispatcher, and diff pane action adapter.
- Use the loaded file as the source of truth for matching and the review cursor for line navigation.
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

When loading user configuration, add each new default only if the effective bindings allow it. Check expanded leader sequences, duplicate keys on intersecting scopes, and prefix conflicts. Explicit bindings and existing defaults retain priority. An explicit empty binding list still disables that action's defaults. Show the actual bindings in the keymap reference.

### Keep the bar in the diff pane

Render the bar as a row above the scroll region that contains the file header and code. Let the scroll region fill the space below the bar. Keep the bar outside the renderer and the overlay registry so the file can scroll and receive focus while the bar is open. This avoids the focus trap and exclusive action routing of the codebase search dialog.

Give the input an accessible name and announce the match position and count. Use native buttons for Previous Match, Next Match, and Close. Keep text editing and IME composition on the normal input path. Enter and Shift+Enter in the input invoke the same navigation actions as the buttons and keep focus in the field. Escape closes the bar from its controls. Close returns focus to the diff pane without scrolling it.

### Match the loaded source and keep the search with that file

Keep the query, matches, and active match in the diff pane. Track bar visibility separately. Clear the search when the displayed file changes and guard against using results from a previous file load. A successful review replacement reloads the document, which also clears the search. The close action keeps the search state for the current file.

Use source lines with their original text and full source line numbers. For a diff, walk the parsed hunks and the gaps between them. Use target lines for context and additions. Include base lines only from deletion ranges. Traverse split rows from top to bottom and use the base side first when a row has matches on both sides. Within a line, order occurrences from left to right. Each occurrence has a side, line number, and start and end offsets. Use the same ordering to find the first match at or after the cursor when the query changes.

The codebase search endpoint provides line results across a review. The open file already supplies the text and diff structure needed for occurrence-level results, including virtual rows and context that is collapsed. Matching in the pane uses the same snapshot as the viewer and avoids a second read.

### Reveal and mark the active occurrence

Reuse the existing side-aware line reveal and virtual layout handling. Pass the match side and line explicitly. Keep DOM focus handling at the caller so a match can scroll into view while the search field keeps focus. Mark the active occurrence separately from the line selection used for comments.

After the renderer lays out the active line, locate its source text using the line and side. Map the offsets across syntax token text nodes to a DOM range. Use the range bounds to draw the active highlight without changing the renderer's syntax markup. Refresh the highlight after a renderer update, wrap change, or virtual row replacement. When wrapping is off, reveal the active occurrence horizontally as well. Discard pending reveal or highlight work when the active match or loaded file changes.

## Risks / Trade-offs

- **Virtual rows and syntax tokens.** Test two matches on one row, a match across token boundaries, wrapped text, and a match outside the horizontal viewport. Verify the range and cursor still identify the same occurrence after a render.
- **Diff alignment.** Test replacement blocks, deletions, renames, and collapsed context before and after a hunk. Use real source line positions to avoid counting unchanged text twice or jumping to the other side.
- **Bar height and focus.** Verify that opening and closing the bar keeps the renderer mounted and preserves the current line. Check in the macOS app that Command+F reaches the action and that Escape and text composition behave in the search field.

## Migration Plan

The change uses the current configuration format. User configurations that already use one of the proposed shortcuts keep the existing binding. The new actions remain available by name.

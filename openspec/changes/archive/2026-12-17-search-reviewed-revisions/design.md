# Design

## Context

`Core` currently sends the repository root to one of two ripgrep providers. The active review snapshot already has the resolved target commit and the contents of both sides of changed text files. The frontend currently calculates display hunks from those contents and opens text search results with a path and line number. See [the proposal](proposal.md) for the problem.

## Goals / Non-Goals

**Goals**

- Use the active review snapshot as the source of search scope and line locations.
- Preserve the literal query, UTF-16 highlight offsets, response size limits, and partial-result indicator.

**Non-Goals**

- Local search from a commit-based review.
- A persistent index of repository contents.

## Decisions

### Search committed text with Git

Bind both search modes to the same `TextSearchProvider` instance when the session uses a commit snapshot. The commit search provider borrows the resolved target and comparison data for the lifetime of the session. Use the configured Git executable and the resolved target object ID with `git grep -I -n -z -F -e <query> <target> --`. Set the output format explicitly and neutralize Git settings that change it. Read the path and line number as NUL-delimited fields, strip the exact revision prefix, and use the text to compute all literal match spans. Reuse the UTF-16 offset logic for target and removed results. Bind each working tree mode to its own ripgrep provider.

A temporary checkout would let Rvw reuse ripgrep output parsing. Direct Git search removes checkout preparation and temporary storage. On the 357-path Rvw tree, the median process time was about 19 ms for both a matching query and a query with no matches. Measure on a larger tree before drawing a wider performance conclusion.

### Use the same hunks for removal search and display

Retain Git's patch hunks for the resolved comparison and associate them with the existing change metadata, which supplies the canonical path and any previous path. Build base-side deletion ranges from those hunks and match only those ranges in the existing old-side text. Use the same hunks to render commit-based text diffs in Pierre. Pass the existing old and new contents to Pierre's patch parser so users can still expand context. Leave working tree diff rendering on its existing path.

Searching the whole base would require a second repository scan and a line map to remove duplicate context results. Searching the deletion ranges avoids that scan. Sharing the hunks also avoids a difference in line pairing when Git and Pierre independently compare files with repeated lines.

### Carry the matching side to navigation

Extend the match model with the side of the diff. Use the comparison entry path to open a changed file, including a rename, and the matching side and line number to select the row. Identify removed results in the overlay. For an unchanged match, use the existing target file read. Reuse the line navigation used for comment locations.

Keep both search actions available for all review sources. In a commit-based review, route both actions through the default search handler and show the same search overlay. Route both API modes through the same commit search function. In a working tree review, use the requested ripgrep mode. Tie result publication to the current review generation as well as the current query.

## Risks / Trade-offs

- **Patch parsing and rendering.** Verify renamed paths, unusual path characters, empty sides, repeated lines, and missing final newlines. Use the existing file metadata for lookup and pass both file contents to Pierre to retain context expansion.
- **Broad queries.** Apply the existing bounded output and result policy to the combined target and removed streams. Return only complete results and set the partial-result indicator if a search limit is reached. Check latency with a selective query and a query that reaches the limit on a larger committed tree.
- **Content limits.** Search can encounter a file whose contents the existing viewer cannot display. Preserve the existing file availability rules and report unavailable content if selected. Commit search errors refer to Git. Working tree search errors refer to ripgrep.
- **Review replacement.** Keep the patch data and target ID in the same snapshot. Dispose of the previous state after in-flight requests release it and discard late results in the UI.

## Migration Plan

Ship the response model and its native and browser consumers together. The search action IDs and key bindings stay in configuration.

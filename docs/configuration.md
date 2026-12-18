# Keyboard controls

Rvw uses a Vim-style keymap for navigation and actions.

## Built-in bindings

| Action identifier | Default keys | Behavior |
| --- | --- | --- |
| `application.close` | `q` | Close Rvw. |
| `review.reload` | `<leader> r` | Reload the active review source. A successful reload discards comments, drafts, and all review state. Copy comments before you reload. |
| `review_source_picker.open` | `<leader> i` | Open the review source picker. |
| `command_line.open` | `:` | Open the footer command input. |
| `keymap_reference.open` | `?` | Open a reference showing the bindings currently in effect. |
| `overlay.submit` | `<S-Enter>` | Submit the active overlay. |
| `cursor.up` | `k`, `<Up>` | Move the active file-tree, diff, or file-finder cursor up. |
| `cursor.down` | `j`, `<Down>` | Move the active file-tree, diff, or file-finder cursor down. |
| `cursor.page.up` | `<C-u>` | Move the active cursor up by half of its visible viewport. |
| `cursor.page.down` | `<C-d>` | Move the active cursor down by half of its visible viewport. |
| `cursor.first` | `g g` | Move the active cursor to the first item. |
| `cursor.last` | `G` | Move the active cursor to the last item. |
| `diff.visual_line` | `V` | Enter linewise Visual selection at the active code row. |
| `diff.side.switch` | `<leader> s` | Switch diff side on the same visual row. If the opposite side is empty, keep the cursor in place. |
| `cursor.center` | `z z` | Center the active cursor in its viewport without moving it. |
| `item.activate` | `<Enter>` | Activate the focused item. |
| `tree.collapse_or_parent` | `h`, `<Left>` | Collapse a directory or focus its parent. |
| `tree.expand` | `l`, `<Right>` | Expand the focused directory. |
| `tree.size.increase` | `>` | Widen the file-tree pane by one step. |
| `tree.size.decrease` | `<` | Narrow the file-tree pane by one step. |
| `focus.file_tree` | `<leader> o` | Focus the file tree. |
| `focus.diff_pane` | `<leader> o` | Focus the diff pane. |
| `tree_mode.changes` | `c` | Show changed files. |
| `tree_mode.files` | `f` | Show all repository files. |
| `item.next` | `] b` | Move to the next file, mode, etc. |
| `item.previous` | `[ b` | Move to the previous file, mode, etc. |
| `file.history.back` | `<C-o>` | Open the previous available file in navigation history. |
| `file.history.forward` | `<C-i>` | Open the next available file in navigation history. |
| `file_finder.open` | `<C-p>`, `<D-p>`, `<leader> f` | Find tracked files and untracked files that Git does not ignore in a working tree review. In a commit-based review, find target files and deletions from the comparison. |
| `file_finder.open.all` | `<leader> F` | Also find local ignored files in a working tree review. In a commit-based review, find the same paths as the default file finder. |
| `codebase_search.open` | `<leader> /` | Search working tree text with ignore rules applied. In a commit-based review, search the target commit and the lines removed by the comparison. |
| `codebase_search.open.all` | `<leader> ?` | Also search local ignored files in a working tree review. In a commit-based review, use the same search as the default action. |
| `file_search.open` | `/`, `<D-f>` | Open Find in File for the displayed text file from either review pane. |
| `file_search.next` | `n` | Go to the next match when the diff pane has focus. |
| `file_search.previous` | `N` | Go to the previous match when the diff pane has focus. |
| `diff.expand.toggle` | `<leader> e` | Expand all unchanged regions in the active diff; repeat to restore collapsed context. |
| `diff.relative_line_numbers.toggle` | `<leader> n` | Toggle relative line numbers in the active diff or full-file text view. |
| `diff.wrap.toggle` | `<leader> w` | Toggle text wrapping in the active diff or full-file text view. |
| `file.path.copy_relative` | `<leader> y` | Copy the active file's canonical repository-relative path. In the file tree this uses the highlighted file; in the diff pane it uses the open file. |
| `file.viewed.toggle` | `r` | Toggle viewed status for the open changed file. Auto-advances to the next unviewed changed file when marking as viewed. |
| `file.path.copy_absolute` | `<leader> Y` | Copy the active file's absolute filesystem path. In the file tree this uses the highlighted file; in the diff pane it uses the open file. |
| `comments.open` | `<leader> c` | Open the list of saved comments for the current review. |
| `comments.add_review` | `c` | Add a review-level comment from the comments list. |
| `comments.copy` | `y` | Copy all review comments as Markdown. |
| `comments.add` | `c` | Add a line comment at the active diff cursor. |
| `comments.add_file` | `C` | Add a file-level comment to the open text file. |
| `comments.edit` | `e` | Edit the comment at the cursor. |
| `comments.delete` | `d d` | Delete the saved comment at the cursor. |
| `comments.clear` | `d a` | Clear all review comments in the current session. |

A decimal count before a supported command repeats or scales that command. For example, `20 j` moves the active cursor down 20 items. The footer shows the current mode, count, and any pending multi-key sequence.

Press `?` to show/search the current bindings.

In Find in File, press Enter or Shift+Enter to navigate while you edit the query.
Press Escape to close the bar and focus the diff. The next and previous match keys still use the current query.

For range comments, use `diff.visual_line` to select lines, then `comments.add` to add a comment.

## User configuration

Rvw reads `~/.config/rvw/config.json` once when the application starts.

The JSON root accepts optional `keybindings`, `diff`, `comments`, `commandLine`,
and `executables` objects.

Use `keybindings.normal` to change bindings. Each key must be an action identifier
from the table above. Each value must be an array of key sequences.
A sequence is a non-empty array of key strings. Set `keybindings.leader` to change
the `<leader>` key. The default is `<Space>`.

Use `diff.wrapLines` and `diff.relativeLineNumbers` to set the initial display.
Both values must be booleans. Text wraps by default, and line numbers are absolute.
Set `"wrapLines": false` to scroll long lines horizontally.
Set `"relativeLineNumbers": true` to show each code row's distance from the cursor.
The cursor row shows its source line number.
The toggle actions change these settings for the current session, including files opened later.
The `diff.expand.toggle` action changes only the open diff. Each new file starts with collapsed context.

Use `comments.types` to set an ordered list of comment type objects. Each object
supports only a required `name` and an optional `description`; names must be
unique, non-blank strings with no line breaks.

| Type | Built-in description |
| --- | --- |
| `ISSUE` | Must fix |
| `QUESTION` | Needs clarification |
| `NITPICK` | Optional improvement |

Omitted descriptions use the built-in description when one exists. Custom types
have no built-in description. The `Comment Types` legend lists only types used
by at least one comment, in configured order; blank or whitespace-only
descriptions and repeated type names are omitted. A blank description does not
remove the `[TYPE]` tag from individual comments. An empty `types` array
disables comment types.

Set `comments.defaultType` to `null` (the default) or a name from the list, and
use `Tab`, `Shift+Tab`, or the dropdown to change the type in the editor. Set
`comments.intro` and `comments.outro` to strings copied before and after the
comment list; both default to empty strings.

`comments.showTypeDescriptions` is a boolean that defaults to `true`. Set it to
`false` to omit the `Comment Types` section. When present, copied Markdown
starts with `# Reviewing <repository>: <source>`, followed by the non-empty
intro, the optional `Comment Types` legend, the `Review comments` section when
review comments exist, the `File and line comments` section when file or line
comments exist, and the non-empty outro. Section headings use H2.

Press `:` in Normal mode to enter an action name or alias, then press `<Enter>` to run it.
Names are case-sensitive. Press `<Esc>` to cancel.
In the command input, use Up Arrow and Down Arrow to move through command history.
Use `commandLine.aliases` to map aliases to action identifiers from the table above.
Alias names must be non-empty, contain no whitespace, and differ from all action identifiers.
Configure the opening key with `command_line.open`.

This example changes bindings for four actions and disables the `comments.copy` binding.
It also sets the leader key, display options, comment type descriptions, and command aliases:

```json
{
  "keybindings": {
    "leader": "\\",
    "normal": {
      "cursor.up": [["w"], ["<Up>"]],
      "cursor.down": [["s"], ["<Down>"]],
      "focus.file_tree": [["<leader>", "t"]],
      "comments.edit": [["<leader>", "E"]],
      "comments.copy": []
    }
  },
  "diff": {
    "relativeLineNumbers": true,
    "wrapLines": false
  },
  "comments": {
    "types": [
      { "name": "ISSUE", "description": "Must fix" },
      { "name": "QUESTION", "description": "Needs clarification" },
      { "name": "NITPICK", "description": "Optional improvement" }
    ],
    "defaultType": null,
    "showTypeDescriptions": true,
    "intro": "Review this code.",
    "outro": "Summarize your changes."
  },
  "commandLine": {
    "aliases": {
      "clear": "comments.clear",
      "reload": "review.reload"
    }
  }
}
```

A configured action replaces all its default bindings. An empty array disables its
keyboard binding, but its action name remains available in the command line.
Actions absent from the file keep their default bindings.
When a new Find in File default conflicts with an existing binding, Rvw keeps the existing binding. Find in File actions remain available by name.

A binding cannot also be a prefix of another binding. For example, do not bind
both `g` and `g g`.

## Key notation

- Printable keys use the character produced by the keyboard, such as `j`, `G`, `/`, or `0`. Letter case is significant.
- Named keys use angle brackets: `<BS>`, `<Del>`, `<Down>`, `<End>`, `<Enter>`, `<Esc>`, `<Home>`, `<Left>`, `<PageDown>`, `<PageUp>`, `<Right>`, `<Space>`, `<Tab>`, and `<Up>`.
- Modified keys use `C` for Control, `M` for Option/Alt, `D` for Command/Meta, and `S` for Shift. Combine modifiers in that order, followed by a lowercase printable key or a named key: `<C-p>`, `<D-p>`, `<C-S-k>`, or `<M-Left>`.
- Multi-key sequences contain one JSON string per key and preserve order: `["g", "d"]`.
- Use `<Space>`, not a literal space. `<leader>` is a placeholder in `keybindings.normal` sequences that expands to the `keybindings.leader` key, or `<Space>` when `leader` is omitted.

## Executable paths

Use `executables` in `~/.config/rvw/config.json` to select Git, GitHub CLI,
and ripgrep:

- `git`: Open reviews, read repository data, and search commit-based reviews. Use Git 2.41 or later for commit-based reviews so Rvw can read attributes from the target commit.
- `gh`: List open pull requests with GitHub CLI.
- `rg`: Search working tree text with [ripgrep](https://github.com/BurntSushi/ripgrep).

```json
{
  "executables": {
    "git": "/usr/bin/git",
    "gh": "/opt/homebrew/bin/gh",
    "rg": "/opt/homebrew/bin/rg"
  }
}
```

Use an absolute path. The selected file must be executable.
If a setting is absent, Rvw finds the corresponding
command (`git`, `gh`, or `rg`) on its process `PATH`.
If you omit the `executables` object, Rvw looks up all three commands on its
process `PATH`.

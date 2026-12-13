<h1 align="center">Rvw</h1>

<p align="center">
  Rvw (Review) is a code review and annotation tool designed for fast iteration with AI agents during development
</p>

<p align="center">
  <img width="130" alt="Rvw" src="./assets/icon/rvw-rounded.png"/>
</p>

<p align="center">
  <b><a href="#installation">Installation</a></b> | <b><a href="#usage">Usage</a></b> | <b><a href="./docs">Documentation</a></b>
</p>

<img src="./assets/screenshot.png" alt="Rvw" width="100%"/>

## Installation

Install Rvw with Homebrew.

```bash
brew install --cask HayesBarber/tap/rvw
```

## Usage

Run `rvw` from the root or any subdirectory of a Git worktree to review the full
worktree.

```bash
rvw [--directory DIR] [--log-level LEVEL] [-i | -r RANGE | -l]
rvw pr TARGET [--directory DIR] [--log-level LEVEL]
rvw pr --help
```

Use a pull request number or paste a GitHub pull request URL.

```bash
rvw pr 123
rvw pr 'https://github.com/owner/repo/pull/123/changes'
```

Both commands fetch pull request 123 from the selected worktree's `origin`
remote. Use `--directory DIR` to select a different worktree.

| Option | Purpose |
| --- | --- |
| `-i`, `--interactive` | Open the review source picker at startup. |
| `-r RANGE`, `--range RANGE` | Review a commit range, for example `main..HEAD`. |
| `-l`, `--last-commit` | Compare `HEAD` with its first parent. |
| `--directory DIR` | Select a directory in a Git worktree. |
| `--log-level LEVEL` | Set the [log level](./docs/logging.md). |
| `-h`, `--help` | Show help for the current command. |
| `-v`, `--version` | Show the Rvw version. |

Browse the files and diffs. Add review comments. Copy the comments to the
clipboard and paste them into your AI tool.

> Rvw stores comments in memory. Copy your comments before you close the app window.

### Agent skill

The [Rvw skill](./skills/rvw/SKILL.md) helps your agent recognize and read
copied review comments. To ask your agent to install it, copy this prompt
into your conversation.

```text
Install the Rvw skill from https://github.com/HayesBarber/rvw/blob/main/skills/rvw/SKILL.md so you can use it in future conversations. Use the skill installation method for this agent.
```

For manual setup, copy the `skills/rvw` folder to a location where your agent
loads skills. See your agent's setup instructions for that location.

## Configuration

See the [Vim-style keybindings](./docs/configuration.md#built-in-bindings).
Use the [configuration file](./docs/configuration.md#user-configuration) to
change bindings and review settings. You can also set the
[executable paths](./docs/configuration.md#executable-paths) for Git, GitHub CLI,
and ripgrep.

## Acknowledgements

- Rvw was inspired by [tuicr](https://tuicr.dev/)
- The frontend is centered around [pierre/diffs](https://diffs.com/) and [pierre/trees](https://trees.software/)

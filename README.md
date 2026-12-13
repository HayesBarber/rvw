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

Run `rvw -h` for all options or `rvw pr -h` for pull request usage.

```bash
rvw -r main..HEAD
rvw -r 'https://github.com/HayesBarber/rvw/compare/v3.0.0...v3.1.0'
rvw pr 123
```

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
change bindings and review settings. See [logging](./docs/logging.md) for log
levels. You can also set the
[executable paths](./docs/configuration.md#executable-paths) for Git, GitHub CLI,
and ripgrep.

## Acknowledgements

- Rvw was inspired by [tuicr](https://tuicr.dev/)
- The frontend is centered around [pierre/diffs](https://diffs.com/) and [pierre/trees](https://trees.software/)

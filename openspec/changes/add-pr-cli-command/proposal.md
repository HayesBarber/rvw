# Proposal

## Why

The public Rvw CLI handles all launch options in one parser. A command tree gives each future command its own arguments and help, and pull request review provides the first use for that structure.

## What Changes

- **BREAKING** Replace the public `rvw --pr NUMBER` option with `rvw pr NUMBER`.
- **BREAKING** Replace the bare directory argument with the global `-d DIR` or `--directory DIR` option.
- Use `zli` to dispatch commands and generate help. Add separate modules for the root command, the `pr` command, and shared launch code.
- Keep `rvw` as the default launch command. Define `--directory` and `--log-level` once as global options.
- Update the CLI usage documentation and tests for the new command syntax.

## Capabilities

### New Capabilities

- `review-cli` describes how users select and launch reviews from the public `rvw` command.

### Modified Capabilities

## Impact

- Public CLI startup, launch tests, and README usage.
- Zig package manifest and the build targets for the packaged CLI and its tests.

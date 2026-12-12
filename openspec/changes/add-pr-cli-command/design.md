# Design

## Context

`src/main.zig` parses the public CLI, loads configuration, resolves the review source, and invokes `/usr/bin/open`. The packaged CLI and two CLI test targets compile this entry point. The macOS app receives its own arguments after `--rvw-cli-launch`.

## Goals / Non-Goals

**Goals**

- Give each public command its own definition and handler.
- Share launch logic through an Rvw request type that CLI tests can construct directly.

**Non-Goals**

- The change is limited to the public desktop CLI. The development server and the macOS app consume their existing argument formats.

## Decisions

### Register commands in `src/cli/root.zig`

Pin `zli` v7.1.0 in the Zig package manifest. Its release uses Zig 0.17.1 in CI and provides command registration, required and optional positional arguments, and generated help. A struct-based parser such as `zig-args` would give Rvw typed flags and subcommands. Rvw would still need to manage more of the help and dispatch code. [zli release](https://github.com/xcaeser/zli/releases/tag/v7.1.0) · [zig-args features](https://github.com/ikskuh/zig-args#features)

`src/main.zig` passes `std.process.Init` to `src/cli/root.zig` and returns the exit status. `root.zig` defines the default command, registers `pr`, and sets up help and version. Register `--directory` and `--log-level` as persistent flags on the root. Subcommands inherit them. Read and validate the global options in the shared command function in `launch.zig`. The default directory is the current directory.

`src/cli/pr.zig` defines `NUMBER` as its only positional argument. Let `zli` enforce that it is required and show how to get help. Pass the number as text to the existing `pull_request.parseNumber` function so it keeps the positive decimal rule. Use the library's default handling for repeated flags. The root handler owns the root review source flags and rejects combinations that select different sources. All explicit directory paths use `--directory`, so the CLI can reserve bare words for subcommand names at the root.

### Share launch code in `src/cli/launch.zig`

Use an Rvw launch request with a directory, an optional log level, and a tagged union for the review source. The union can represent the worktree, the interactive picker, a commit range, the last commit, or a pull request. One source per request prevents the launcher from receiving conflicting selections.

Both handlers call the shared command function in `launch.zig`. It builds the request and passes it to the launcher. The launcher loads user configuration, resolves the canonical worktree with the configured Git executable, resolves the source, and opens the app. It supplies the resolved range and PR number to the app for a PR launch. Keep the process exit handling at the CLI boundary so help and argument errors can run without configuration or worktree access.

## Risks / Trade-offs

- The parser inherits global flags from the root. Check both positions around `pr` and verify that its help lists the global flags with the pinned version.
- The CLI test targets and packaged CLI use different build paths. Add the `zli` import to each of the three targets and verify both the tests and the macOS bundle build.

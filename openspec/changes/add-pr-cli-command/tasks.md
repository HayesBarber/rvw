# Tasks

## 1. Shared launch code

- [x] 1.1 Move configuration, worktree and source resolution, and app launch into `src/cli/launch.zig`. Pass a typed request from the current CLI and move the launch argument tests with the launcher. Run `zig build test` to verify worktree resolution, PR range and number forwarding, and interactive launch. Commit the refactor with this checkbox update.

## 2. Public command tree

- [x] 2.1 Pin `zli` v7.1.0 and add it to the packaged CLI and both CLI test targets. Move CLI setup to `src/cli/root.zig` and add `src/cli/pr.zig`. Replace `--pr` with `rvw pr NUMBER` and the bare directory argument with the global `--directory DIR` flag. Register `--log-level` globally. Update README usage and the affected parser and executable tests. Run `zig build test` and `zig build assemble-app`. Verify root help and version, PR help, usage errors for the old forms, and launch from the current directory. Check that `rvw pr` reports the missing number and points to PR help on standard error and exits with status 2. Check directory selection and log level forwarding before and after `pr`. Commit the CLI change with this checkbox update.

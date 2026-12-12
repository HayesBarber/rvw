# Tasks

## 1. Shared launch code

- [ ] 1.1 Move configuration, worktree and source resolution, and app launch into `src/cli/launch.zig`. Pass a typed request from the current CLI and move the launch argument tests with the launcher. Run `zig build test` to verify worktree resolution, PR range and number forwarding, and interactive launch. Commit the refactor with this checkbox update.

## 2. Public command tree

- [ ] 2.1 Pin `zli` v7.1.0 and add it to the packaged CLI and both CLI test targets. Move CLI setup to `src/cli/root.zig` and add `src/cli/pr.zig`. Replace the public `--pr` flag with `rvw pr NUMBER [DIR]`. Update README usage and replace the affected parser and executable tests. Run `zig build test` and `zig build assemble-app`. Check root help and version, command help, `rvw ./pr`, usage errors, PR Git calls from the current directory and an explicit subdirectory, and log level forwarding. Commit the migration with this checkbox update.

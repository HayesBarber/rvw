# Tasks

## 1. Root discovery and review providers

- [x] 1.1 Add worktree discovery and saved-root validation in `src/util/repository.zig`. Use the canonical root for the diff, both file trees, and file reads. Use saved-root validation when the review provider reloads. Test root and nested input, linked worktrees, a submodule or nested repository, symbolic links, and invalid inputs. Check that the providers can access a root-level file and that a reload which finds a parent worktree retains the prior snapshot. Run `zig build test` and commit the changes with this checkbox update.

## 2. App session creation and reload

- [x] 2.1 Discover the root before session source resolution. On session reload, validate the saved root before starting source operations. Extend the session and HTTP tests to check root-relative search and repository operations from nested input, and pull request commands at the selected root. Verify that reload succeeds after removal of the original input directory. Remove or invalidate the nested worktree's Git metadata and verify that reload reports an error, keeps the active session, and does not fetch from the parent repository. Run `zig build test` and commit the changes with this checkbox update.

## 3. CLI launch

- [x] 3.1 Resolve the worktree before the CLI resolves a source or launches the app. Use the selected root for launch, last-commit resolution, and pull request commands. Update the README usage text. Extend CLI tests to check the launch arguments for a nested current directory and an explicit nested path, with working tree and commit range sources. Check last-commit and pull request commands with the configured Git fixture. Check startup diagnostics for all four input errors in the spec. Run `zig build test` and commit the changes with this checkbox update.

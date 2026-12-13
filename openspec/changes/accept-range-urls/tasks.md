# Tasks

## 1. Accept compare URLs

- [x] 1.1 Share GitHub URL validation with the PR command. Parse and decode compare endpoints, then pass the normalized range through the existing CLI launch path. Update root help and the README in the same commit. Run `zig build test` to verify PR URL behavior, both range flags, typed ranges, URL forms with tags, refs and hashes, and early usage errors. Include this checkbox update in the commit.

## 2. Verify range behavior

- [ ] 2.1 Add a regression test with diverged branches that verifies that compare URL input uses the same diff as a typed range and uses the worktree selected by `--directory`. Check that a missing endpoint follows the existing range error path. Run `zig build test` and commit the tests with this checkbox update.

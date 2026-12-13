# Tasks

## 1. Read the target commit

- [ ] 1.1 Use the diff provider's resolved target to build the commit-based file list and read blobs on demand. Keep the worktree providers for working tree reviews. Test both list requests, target text for a file unchanged by the comparison, paths absent from the target, special characters in paths, and unavailable content. Test a moving target ref and successful and failed replacement, including the PR review path. Run `zig build test`. Commit the change with this checkbox update.

## 2. Show target paths in the app

- [ ] 2.1 Use target membership for the Files tree and both finder modes. Keep deleted and renamed base content accessible through Changes. Test path membership during loading and after reload, change badges on target paths, and the existing worktree merge. Update the file finder entries in `docs/configuration.md`. Run `npm test --prefix frontend`. Commit the change with this checkbox update.

## 3. Verify browsing through the app

- [ ] 3.1 Open a range review while the checkout is on the base branch. Confirm that the Files tree and both finders show a target-only file and omit unrelated local tracked, untracked, and ignored files. Open an unchanged file with a local edit and verify the target text. Open a deletion and a rename in Changes and verify the base-side text. Reload to a different target, then switch to a working tree review and verify the two finder modes. Run `zig build test` and commit this checkbox update after the checks pass.

# Tasks

## 1. Read the target commit

- [ ] 1.1 Use the diff provider's resolved target to build the commit-based file list and read blobs on demand. Keep the worktree providers for working tree reviews. Test both list requests, target text for a file unchanged by the comparison, paths absent from the target, special characters in paths, and unavailable content. Test a moving target ref and successful and failed replacement, including the PR review path. Run `zig build test`. Commit the change with this checkbox update.

## 2. Show target and former paths in the app

- [ ] 2.1 Use target membership for both finder modes. Test path membership during loading and after reload and verify the existing worktree merge. Update the file finder entries in `docs/configuration.md`. Run `npm test --prefix frontend`. Commit the change with this checkbox update.
- [ ] 2.2 Build the Files tree from target paths, deletions, and the old paths of renames. Test the status and diff shown when opening a deleted path or either end of a rename. Cover a deleted directory, path conflicts, and the existing Changes mode. Run `npm test --prefix frontend`. Commit the change with this checkbox update.

## 3. Verify browsing through the app

- [ ] 3.1 Open a range review while the checkout is on the base branch. Confirm that the Files tree and both finders show a target-only file and omit unrelated local tracked, untracked, and ignored files. Open an unchanged file with a local edit and verify the target text. Open a deletion and the old path of a rename from their former locations in the Files tree, then verify that Changes opens the same diffs. Verify that the finders list only target paths. Reload to a different target, then switch to a working tree review and verify the two finder modes. Run `zig build test` and commit this checkbox update after the checks pass.

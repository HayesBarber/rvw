# Tasks

## 1. Accept pull request URLs in the CLI

- [ ] 1.1 Parse a GitHub pull request URL in `rvw pr` and pass the extracted number to the existing launch path. Update CLI help and the README with examples for numeric input and pasted links. Explain that the selected worktree's `origin` supplies the PR. Extend parser and executable tests to cover canonical URLs, tab and comment links, invalid hosts and paths, number limits, and the same fetch path for a URL and its bare number. Run `zig build test`. Commit the CLI, tests, documentation, and this checkbox update.

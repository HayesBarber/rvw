# Tasks

## 1. Parse and resolve pull request targets

- [ ] 1.1 Add a parser for numbers and GitHub pull request URLs. Share the GitHub repository-name validation with the remote parser. Add tests for canonical URLs, tab and comment links, invalid hosts and paths, and number limits. Run `zig build test`. Commit the parser, tests, and this checkbox update.
- [ ] 1.2 Add repository matching and separate local ref namespaces for URL targets. Use the configured Git executable and preserve the existing numeric resolver. Add tests for HTTPS and SSH matches, multiple matches, a missing match, and two remotes with the same PR number. Run `zig build test`. Commit the resolver, tests, and this checkbox update.

## 2. Open URL targets from the public CLI

- [ ] 2.1 Carry the optional repository identity through CLI launch arguments, Swift launch parsing, the native bridge, and the Zig session. Use the same matching rules for the CLI fetch and the session fetch. Wire the parser into `rvw pr` and update help, diagnostics, and the README. Extend executable and native tests to cover a pasted tab link with `--directory`, an unmatched repository before fetch, numeric input, and the upstream repository used at session startup. Run `zig build test` and `zig build assemble-app`. Commit the CLI, app, tests, documentation, and this checkbox update.

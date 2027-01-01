# Spec Delta

## ADDED Requirements

### Requirement: Report a successful review launch

Rvw SHALL print one newline-terminated summary to stdout when macOS accepts the launch request. Rvw SHALL include the canonical worktree root even when a caller redirects stdout.

#### Scenario: Launch a range from a subdirectory

- **WHEN** an agent runs `rvw -r main..feature/login` in `/repo/src` and the launch succeeds
- **THEN** the agent receives these lines in order

```text
rvw: Launched review window
Repository: /repo
Base:       main
Target:     feature/login
```

#### Scenario: Preserve refs

- **WHEN** a user supplies a range or a GitHub compare URL
- **THEN** Rvw SHALL display the two supplied refs in full after URL decoding where applicable, including full commit IDs
- **AND** Rvw SHALL omit additional Git lookups for the summary

#### Scenario: Launch a generated range

- **WHEN** a pull request or last commit review launches
- **THEN** Rvw SHALL display the first seven characters of each generated commit ID
- **AND** for a pull request, Rvw SHALL append ` for PR #NUMBER` to the first line with the decimal pull request number

#### Scenario: Review local changes

- **WHEN** the default review launches
- **THEN** Rvw SHALL show HEAD as the base and Worktree as the target

#### Scenario: Select the source later

- **WHEN** the interactive picker launches
- **THEN** Rvw SHALL print only `rvw: Launched review source picker` and the Repository line

#### Scenario: Launch fails

- **WHEN** preparation or launch fails
- **THEN** Rvw SHALL omit the summary and return a nonzero exit code

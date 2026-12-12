# review-agent-skill Specification

## Purpose

Help agents recognize Markdown copied from Rvw and identify the target of each review comment.

## Requirements

### Requirement: Rvw skill is available as an option

The project MUST provide an optional agent skill with setup instructions. The skill MUST explain that users review code in Rvw, add comments, and copy them as Markdown into an agent conversation. The copied Markdown MUST remain self-contained and usable with any agent.

#### Scenario: User wants the agent to install the skill

- **WHEN** a user opens the skill setup instructions in the README
- **THEN** the user can copy a prompt that asks their agent to install the skill from its public repository URL

#### Scenario: User pastes comments in a conversation without the skill

- **WHEN** a user copies review comments from Rvw and pastes them into a conversation without the skill
- **THEN** the Markdown contains the review context, comment targets, comment text, and configured text that Rvw supplies
- **AND** the agent can use the Markdown as plain text

### Requirement: Skill describes the source and comment targets

The skill MUST give a brief description of the export layout, including the review source heading, optional sections, and comment locations. The optional `Comment Types` section in the export supplies the available descriptions for any number of configured types.

#### Scenario: Export contains comments at different locations

- **WHEN** an export has a source heading and comments on the review, a file, and lines in a file
- **THEN** the skill explains how to identify the repository and review source from the heading
- **AND** it distinguishes the review comment, the file path, and the line location, including the diff side and a single line or a range

### Requirement: User sets the requested action

The skill MUST use the surrounding conversation, the comments, and any configured intro or outro text to understand the user's request. The skill MUST leave the action and response process to the user.

#### Scenario: Configured text and the surrounding request provide instructions

- **WHEN** the user asks for an assessment, the intro asks for answers to the review questions, and the outro specifies a response format
- **THEN** the skill treats those instructions as the request

#### Scenario: A comment requests a change

- **WHEN** the conversation gives context for the review and a comment asks for a change
- **THEN** the skill uses the conversation to interpret the request in the comment

#### Scenario: The user supplies no action

- **WHEN** the user pastes an export and neither the export nor the surrounding conversation specifies an action
- **THEN** the skill leaves the action unspecified

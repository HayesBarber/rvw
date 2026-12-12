# Proposal

## Why

Rvw users can copy review comments into an agent conversation. An optional skill can help agents recognize the copied Markdown and identify what each comment refers to. [GitHub issue #327](https://github.com/HayesBarber/rvw/issues/327)

## What Changes

- Add an agent skill that explains Rvw and the copy-and-paste workflow.
- Describe the general layout of copied Markdown, including the source heading, optional sections, and configured intro and outro text.
- Show how the export identifies comments on the review, on a file, or on lines in a file.
- Use the user's request to determine what to do with the comments. Keep the copied Markdown usable on its own.

## Capabilities

### New Capabilities

- `review-agent-skill` covers recognition and interpretation of Rvw review Markdown through an optional agent skill.

### Modified Capabilities

## Impact

- Adds a skill to the repository. The README links to the skill and gives users a prompt they can copy to ask their agent to install it.
- The skill uses the existing clipboard export format. Users can paste the same Markdown into any agent conversation.

# Design

## Context

The clipboard action supplies the repository name and source label to the Markdown serializer. The serializer places the source heading before any configured intro. It includes each comment section only when that section has comments. The configuration and serializer tests show when the type descriptions appear.

- [Proposal](proposal.md)
- [Skill requirements](specs/review-agent-skill/spec.md)

## Goals / Non-Goals

The skill will be a portable Markdown reference. Its use starts when the agent receives copied text or the user asks about the Rvw review workflow. The scope ends at recognition and interpretation of the review text.

## Decisions

### Publish one skill file in the repository

Put the skill in `skills/rvw/SKILL.md` with the name `rvw` and a description that mentions pasted Rvw reviews. Link directly to it from the README near the copy-and-paste workflow. Give users this prompt in a plain-text code block so they can copy it into their agent.

```text
Install the Rvw skill from https://github.com/HayesBarber/rvw/blob/main/skills/rvw/SKILL.md so you can use it in future conversations. Use the skill installation method for this agent.
```

For manual setup, tell users to copy the `rvw` folder to a skill location that their agent supports. Refer users to their agent's setup instructions for that location.

A repository file lets the project maintain the skill with the export format. Homebrew packages the Rvw app. The agent's own setup instructions cover where it loads skills. Keep Rvw command usage in the existing README usage section.

### Show the export layout

Use the `# Reviewing <repository>: <source>` heading and the comment section headings together as recognition cues. The user's identification of the text as Rvw output can also supply context. Use one short example to show review, file, and line comments. Explain that each comment section appears when it has comments. Identify `Comment Types` as an optional section where the export provides descriptions for any number of configured types.

Explain `old` and `new` as file versions in line locations. The surrounding conversation and configured intro and outro can guide how the agent uses the comments. A comment can contain its own request or provide context for the review.

## Risks / Trade-offs

- **Format changes** → Check the skill's example against the serializer and the clipboard action tests when the export format changes.
- **Install locations vary by agent** → Give a direct link to the skill and refer to the agent's instructions for where to put it.

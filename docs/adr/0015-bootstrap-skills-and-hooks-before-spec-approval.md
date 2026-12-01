# ADR-0015: Build review skills and hooks before specification approval

Status: Accepted
Date: 2026-12-01
Decided by: Owner (thulaen)

## Context

Ground rule 1 forbids code before the specification is approved. Ground rule 5 requires nine reviews before every commit, and the skills and hooks that enforce them do not exist.

## Decision

The owner approved an explicit exception: build the nine review skills, the adversarial-reviewer subagent definition, AGENTS.md, the Claude Code blocking hooks and the Lefthook configuration first. No project code is covered by this exception.

## Alternatives considered

Skills only as Markdown, with hooks after approval. Skills and hooks after approval with manual reviews meanwhile.

## Consequences

The exception ends when the specification is approved. The specification still documents these files. Hook scripts use shell only, never Python.

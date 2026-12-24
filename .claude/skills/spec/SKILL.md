---
name: spec
description: Interview the user to clarify a feature and write a spec with verifiable acceptance criteria to docs/specs/<feature>.md, as the basis for implementation and review.
when_to_use: The user brings a new feature or larger change that is not fully thought through, says "design it first / write a spec / help me pin down the requirements", or the change spans several modules or has clear trade-offs. Not for small changes or bug fixes.
argument-hint: "<feature description>"
allowed-tools: Read, Grep, Glob, Write, AskUserQuestion, Bash(git log *), Bash(git diff *)
---

# Write a spec: $ARGUMENTS

The goal is a spec that **a fresh session** can implement without asking again and that **a reviewer** can check item by item.

1. **Understand the current state**: read the relevant code, existing `docs/specs/` and `.claude/CLAUDE.md`; find which packages, routes, configuration and data the change touches. Do not ask what the code already answers.
2. **Ask the user** with AskUserQuestion, at most 4 questions per round, design-changing questions first:
   - scope: what to do, and **explicitly what not to do**
   - behaviour: inputs, outputs, errors, boundaries
   - constraints: compatibility, performance, security, dependencies, multiple replicas
   - trade-offs: when there are several viable designs, list their costs and let the user choose
   Stop once every acceptance criterion can be written; do not ask questions for the sake of it.
3. **Write the spec** from [template.md](template.md) to `docs/specs/<kebab-case-name>.md`. Every acceptance criterion must be **verifiable**: a test name, a command or an observable behaviour; never "performs well" or "clean code".
4. **Ask the user to confirm** the spec and revise it.
5. **Hand over**: tell the user the next steps:
   - `/clear` or a new session, then "implement docs/specs/<name>.md".
   - After implementing, ask for a review against the spec: "review the changes against docs/specs/<name>.md" (the `go-reviewer` subagent, where the repository has it).

This skill writes the spec only, never implementation code.

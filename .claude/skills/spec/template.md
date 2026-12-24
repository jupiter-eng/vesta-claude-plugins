# <Feature name>

- Status: draft / confirmed / implemented
- Date: YYYY-MM-DD

## Background

Why, and whose problem it solves (2-3 sentences).

## Scope

**In scope:**
- …

**Out of scope:**
- … (explicit exclusions, to stop scope creep)

## Behaviour

Routes, inputs and outputs, state changes. For HTTP, give the method, path, request and response examples and error codes.

| Scenario | Input | Expected result |
|---|---|---|
| Normal | … | … |
| Invalid input | … | 400, `{"error": "..."}` |

## Design

Packages and main changes, new configuration keys (and where each environment's value comes from), behaviour with multiple replicas. If there were several options, state the chosen one and why the others were rejected.

## Acceptance criteria

Each must be verifiable, with how it is verified.

- [ ] AC1: <behaviour> - verified by `TestXxx_Yyy`
- [ ] AC2: <behaviour> - verified by running the service: `GET /xxx` returns 200
- [ ] AC3: `.claude/scripts/verify.sh` passes

## Open questions

Anything not yet decided ("none" if there is nothing).

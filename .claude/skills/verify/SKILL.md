---
name: verify
description: Run every local check before committing with .claude/scripts/verify.sh and report each result.
when_to_use: After a set of changes, before saying "done", committing or pushing; when the user says "run the checks / verify".
allowed-tools: Read, Grep, Bash(.claude/scripts/*), Bash(git diff *), Bash(git status *)
---

# Verify

1. Run `.claude/scripts/verify.sh`. What it covers is in its header.
2. If a check fails, stop and fix the cause; never skip it and never bypass with `--no-verify`. To call a failure pre-existing, show that the same check fails on `origin/main`.
3. Run what the script cannot, when the change calls for it: see "Commands" and "Definition of done" in `.claude/CLAUDE.md`.

## Report

List each check: command, result (pass / fail / skipped and why). Quote the key error text for failures. Only say "ready to commit" when every check that applies passed.

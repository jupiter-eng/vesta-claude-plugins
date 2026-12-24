---
name: rules-audit
description: Audit whether the AI coding rules still match the repository - .claude/CLAUDE.md, rules, agents, skills, hooks and .claude/lessons.md - and propose removing or fixing stale, conflicting or redundant content, or turning it into tool checks.
when_to_use: The session-start reminder says the last review is over 30 days old; after upgrading the toolchain or a framework; when the user says "check the rules / are the rules out of date".
allowed-tools: Read, Grep, Glob, Edit, Write, Bash(.claude/scripts/*), Bash(git log *), Bash(git diff *), Bash(wc *)
---

# Rules audit

The goal is rules that are **shorter and more accurate**, not more numerous. Every finding needs evidence (`file:line`, command output).

## Checks

1. **Matches the repository**: do the paths, commands, versions and structure mentioned in the rules still exist and still hold? Check each one with Grep or Glob.
2. **Commands work**: run the ones in the `.claude/CLAUDE.md` table, except those that have side effects or keep running; fix any that fail.
3. **Branches and CI**: do the statements about branches, workflows and what a merge or tag triggers match `.github/workflows/`?
4. **Redundancy**: general knowledge the model already has, rules lint already enforces, content repeated across files or already in `AGENTS.md`, `README.md` or an ADR. Propose deleting it.
5. **Conflicts** between files, or between rules and the code.
6. **Tool checks**: which written rules could become lint rules, hooks or tests?
7. **Lessons**: propose deleting entries in `.claude/lessons.md` that are already enforced or stale; propose promoting recurring ones.
8. **Size**: count the always-loaded lines (`.claude/CLAUDE.md`, what it imports, and rules without `paths`); propose cuts if over 200.
9. **Skill triggers**: do `description` and `when_to_use` say clearly when to use each skill? Are any unused or overlapping?

## Output

1. A table of findings: location | problem | evidence | proposal (delete / change / turn into a tool check).
2. Wait for the user's confirmation before changing anything. Run `.claude/scripts/verify.sh` after the changes.
3. Write today's date (YYYY-MM-DD) to `.claude/rules-reviewed-at` and commit it with the changes.

---
name: push
description: Push the current feature branch the reviewed way - .claude/scripts/verify.sh runs every check, then git push. Stops before pushing on any defect.
when_to_use: Only when the user types /push. Invoking it is the user's approval to push this branch; it is not approval to open or merge a PR.
disable-model-invocation: true
argument-hint: "(no arguments; pushes the current branch)"
allowed-tools: Read, Grep, Glob, Bash(git status *), Bash(git diff *), Bash(git log *), Bash(git rev-parse *), Bash(git fetch origin *), Bash(git add *), Bash(git commit -m *), Bash(git push -u origin *), Bash(.claude/scripts/*), Bash(gh pr list *)
---

# Push the current branch

Run the steps in order. Any step that fails stops the skill **before** `git push`: report what failed with its output and wait for the user. Never skip a check (`SKIP_*`, `--no-verify`), force-push, or push to `main`: they are reached through PRs.

## Preconditions

- `git rev-parse --abbrev-ref HEAD` is a feature branch, not one of the branches above and not `HEAD` (detached).
- `git config core.hooksPath` is `.githooks`; if not, run `git config core.hooksPath .githooks`. The guard hook blocks pushes without it.
- `git status --porcelain` is empty. If not, list the changes and ask the user to commit or discard them; do not commit them yourself.
- `git fetch origin main`, then `git log --oneline origin/main..HEAD` is not empty; otherwise there is nothing to push.

## Push

`git push -u origin <branch>` with the branch name written out (the guard hook blocks bare pushes it cannot resolve). The pre-push hook runs `.claude/scripts/verify.sh`; if it fails, report the output and stop. Do not retry with a skip.

## Report

- A table of the steps: command or agent, result (pass / fail / skipped and why).
- Review findings, if any, and what the user decided.
- The commits pushed: `git log --oneline origin/main..HEAD`.
- The open PRs of the branch: `gh pr list --head <branch> --json number,url,baseRefName`. If there is none, suggest one, but do not open it without the user's go-ahead. After a PR exists, `/loop 15m /pr-watch` handles bot feedback.

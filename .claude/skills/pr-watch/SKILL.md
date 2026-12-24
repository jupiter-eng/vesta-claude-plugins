---
name: pr-watch
description: Check review-bot feedback and CI on the current PR, fix only real defects, reply to the rest, with a cap on fix rounds; with /loop it keeps watching until done.
when_to_use: After a PR is opened and the user asks to "watch the PR / handle the review bot's comments / fix what the bot found", or when called periodically by /loop.
argument-hint: "[PR number; default is the current branch's PR]"
allowed-tools: Read, Grep, Glob, Edit, Write, Bash(.claude/scripts/pr-feedback.sh *), Bash(gh pr view *), Bash(gh pr checks *), Bash(gh pr diff *), Bash(gh pr comment *), Bash(gh run view *), Bash(gh api repos/*/pulls/*/comments/*/replies -f body=*), Bash(.claude/scripts/*), Bash(git status *), Bash(git diff *), Bash(git log *), Bash(git add *), Bash(git commit *), Bash(git push), Bash(git pull --rebase)
---

# Handle PR feedback: $ARGUMENTS

Continuous use: `/loop 15m /pr-watch [PR]`. Where the repository has an AI review workflow (`ai-review.yml`), it posts as `github-actions[bot]` and usually takes 20+ minutes, so do not poll faster.
Each invocation runs **one round** of the steps below.

## 1. Check the state

Run `.claude/scripts/pr-feedback.sh status [PR]` and act on `next`:

| next | Action |
|---|---|
| `stop` / `done` | Report (step 5) and finish; inside /loop, also end the loop |
| `wait` | Change nothing. Inside /loop, check again later; otherwise tell the user to run it again later |
| `limit` | Change no more code. List the remaining feedback for a human and end the loop |
| `fix` | Go to step 2 |

## 2. Start a round

Run `.claude/scripts/pr-feedback.sh round <PR>`. Exit code 3 means the rounds are used up: treat it as `limit`.

## 3. Classify every item (to avoid over-fixing)

Put each `pending` item and each failing check into one class:

- **Fix**: real defects - logic errors, nil dereferences, data races, resource leaks, security issues, swallowed errors, missing tests for new behaviour, missing distributed locking for scheduled jobs, and CI failures caused by this PR.
- **Reply, no change**: style and naming preferences, optional "consider ..." suggestions, refactors outside this PR, suggestions that conflict with `.claude/CLAUDE.md` or the spec, false positives. Give the reason in one or two sentences.
- **Ask a human**: anything touching public routes or response formats, architecture, spec scope, new dependencies, or a decision the user already made. Change no code; list it in the summary.
- **Nothing to do**: summaries without actionable content (e.g. "Review complete: 0 finding(s)"), walkthroughs, thanks. Mark handled without replying.
- A bot repeating something already answered with "no change": change nothing, mark handled.
- Failing checks unrelated to code (approvals, external gates): leave them and mention them in the summary.

When unsure whether something is a real defect, write a test that reproduces it first; if it cannot be reproduced, reply with that and do not change the code.

## 4. Fix and respond

1. Make the smallest change; no unrelated refactoring; never loosen or delete tests. For CI failures, read `gh run view <run-id> --log-failed`.
2. Run `.claude/scripts/verify.sh` and commit only when it passes. If it fails, fix it; if it cannot be fixed this round, stop and report.
3. Put all fixes of the round in one commit: `fix: address review feedback (round N)`. Then `git pull --rebase` and `git push`.
4. Reply to every item:
   - inline comments (`kind: inline`): `gh api repos/{owner}/{repo}/pulls/<PR>/comments/<commentId>/replies -f body='...'`, with the commit SHA when fixed or the reason when not. Keep exactly this form: it is the only `gh api` call this skill pre-approves; any other `gh api` call asks the user, because `gh api` can also delete, merge or change settings.
   - `review` / `comment` items: one combined `gh pr comment <PR> --body '...'`.
5. Run `.claude/scripts/pr-feedback.sh handled <PR> <id>...` for every item classified this round, including "no change" and "nothing to do".

## 5. Report

A table of the round: feedback (link) | class | action (commit SHA or reason). Then rounds used / max, CI status, and anything a human must decide.

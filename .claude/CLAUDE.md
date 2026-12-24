# vesta-claude-plugins

A Claude Code plugin marketplace. Each plugin lives in `plugins/<name>/`; the catalogue is `.claude-plugin/marketplace.json`. **This repository is public.**

## Working principles

- Reply in the language the user writes in; keep code, commands, identifiers and error messages as they are. What gets committed is in English; the existing README and skill texts are Chinese and stay so.
- **Never guess; act only on solid evidence.** Before changing code, reproduce the problem and locate the root cause. Do not assume what a file contains, what an API does, which version is in use or what is deployed: read the file, the library source, or run the command. If the evidence is not enough, collect more or ask.
- After a change, prove it worked by rerunning the reproduction. Report failures as they are, with the original output; state every check that was not run.
- Cite the source of a conclusion (`path:line`, command output or a link), and separate what was observed, what is inferred and what is verified.

## Commands

| Purpose | Command |
|---|---|
| First-time setup, once per clone | `git config core.hooksPath .githooks` |
| **Every check before committing** | `.claude/scripts/verify.sh` |
| Tests of the hooks below | `.claude/scripts/test-hooks.sh` |

## Conventions

- **Nothing internal goes in**: no customer or colleague names, hosts, addresses, account ids, credentials or excerpts of internal documents, in examples either.
- `plugin.json` has no `version` on purpose, so that users follow the commits of this repository (see `README.md`). `claude plugin validate .` warns about it: expected, do not add one.
- A new plugin needs `plugins/<name>/.claude-plugin/plugin.json`, its components and an entry in `marketplace.json`.
- A skill's `description` decides when it triggers: after changing one, try requests that should trigger it and some that should not.
- `.claude/` configures work on this repository; `plugins/` is what users install. Do not mix them up.

## Ways of working

- **Larger changes** start with a spec: `/spec` interviews the user and writes `docs/specs/<name>.md`.
- **Work happens in a git worktree that starts from the latest `origin/main`**: `git fetch origin main`, then `EnterWorktree` (named after the task in kebab-case). Exceptions: read-only tasks and one- or two-line fixes. Never remove a worktree or branch without the user's approval.
- **Pushing**: only when the user asks, after `/verify`; `/push`, typed by the user, does both. Opening a PR is a separate decision; after that, `/pr-watch` handles bot feedback, with at most 3 rounds of fixes.
- **Lessons**: after a correction from the user, or when the same mistake happens twice, record it with `/lesson`. Run `/rules-audit` about every 30 days.

## Hooks that run automatically

Claude Code loads its hooks only when it is started inside this repository; they act on the session's current checkout.
- At session start, the lesson index and a rules-review reminder are printed.
- These Bash commands are blocked (`.claude/hooks/guard-bash.sh`): reading credential files; force pushes; pushes that land on `main`; skipping git hooks (`--no-verify`, `SKIP_*`, `core.hooksPath`); any push while the pre-push hook is not enabled. Without `jq`, every git push and commit is blocked.
- **`git push` runs `.githooks/pre-push`**, which is `.claude/scripts/verify.sh`, for people and for Claude. It needs the first-time setup above. People can skip it (`SKIP_LINT=1`, `SKIP_HOOKS=1`, `--no-verify`); Claude never does.
- The hooks and the permission rules in `.claude/settings.json` guard against mistakes; they are not a security boundary. Hook behaviour is pinned by `.claude/scripts/test-hooks.sh`: change a hook and its cases together.

## Git and CI

- Work on a branch from `origin/main` and open a PR into `main`.
- Commit messages: Conventional Commits in English, e.g. `docs: explain how a release is made`.

## Boundaries

- **Ask first**:
  - pushing anything the user has not asked for, and creating or merging a PR
  - changing `.github/workflows/`, the `Dockerfile` or deployed configuration
  - deleting files or branches, and major-version dependency upgrades
- **Never**:
  - committing credentials, tokens or local configuration files, or printing their values
  - loosening assertions or deleting test cases to make tests pass

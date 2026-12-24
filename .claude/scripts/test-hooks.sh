#!/usr/bin/env bash
# Tests for the Claude Code hooks in .claude/hooks: feeds crafted hook input and checks the exit code
# (2 = blocked, 0 = allowed). Builds throwaway git repositories under a temp directory, so the result
# does not depend on the state of this checkout. No network.
#
# Usage: .claude/scripts/test-hooks.sh   (also run by .claude/scripts/verify.sh)
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 1
hooks="$PWD/.claude/hooks"
command -v jq >/dev/null || { echo "FAIL: jq is required by the hooks and by this test" >&2; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

# Fixtures: a remote with the core branches main and release plus the unprotected staging, and three clones.
git init -q --bare "$tmp/remote.git"
git init -q -b main "$tmp/seed"
git -C "$tmp/seed" commit -q --allow-empty -m init
git -C "$tmp/seed" push -q "$tmp/remote.git" main main:release main:staging
git -C "$tmp/remote.git" symbolic-ref HEAD refs/heads/main
git clone -q -b release "$tmp/remote.git" "$tmp/on-core"    # current branch is a core branch
git clone -q "$tmp/remote.git" "$tmp/feat"                     # feat/x without an upstream
git -C "$tmp/feat" switch -q -c feat/x
git clone -q "$tmp/remote.git" "$tmp/feat-up"                  # feat/y tracking origin/release
git -C "$tmp/feat-up" switch -q -c feat/y --track origin/release
ontest="$tmp/on-core" feat="$tmp/feat" featup="$tmp/feat-up"

fail=0 count=0
expect() { # expect <BLOCK|allow> <cwd> <command>
  local want=$1 cwd=$2 cmd=$3 out rc got
  out=$(jq -nc --arg c "$cmd" --arg d "$cwd" '{cwd: $d, tool_input: {command: $c}}' | bash "$hooks/guard-bash.sh" 2>&1)
  rc=$?
  if ((rc == 2)); then got=BLOCK; else got=allow; fi
  count=$((count + 1))
  if [[ "$got" != "$want" ]]; then
    fail=1
    printf 'FAIL guard-bash: want %s, got %s (exit %d) for [%s] in %s\n  %s\n' "$want" "$got" "$rc" "$cmd" "${cwd#"$tmp"/}" "$out"
  fi
}

# --- pushes that land on a protected branch
expect BLOCK "$feat" 'git push origin main'
expect BLOCK "$feat" 'git push -u origin main'
expect BLOCK "$feat" 'git push origin release'
expect BLOCK "$feat" 'git push origin HEAD:refs/heads/release'
expect BLOCK "$feat" 'git push origin feat/x:release'
expect BLOCK "$feat" 'git push origin "main"'
expect BLOCK "$feat" 'git push origin --delete release'
expect BLOCK "$feat" 'git push origin :main'
expect BLOCK "$feat" 'git push origin :'
expect BLOCK "$feat" 'git push origin "refs/heads/*:refs/heads/*"'
expect BLOCK "$feat" 'git push --all origin'
expect BLOCK "$feat" 'git push --mirror origin'
expect BLOCK "$ontest" 'git push'
expect BLOCK "$ontest" 'git push origin'
expect BLOCK "$ontest" 'git push origin HEAD'
expect BLOCK "$ontest" 'git push -o ci.skip origin'
expect BLOCK "$ontest" 'git push --push-option ci.skip origin'
expect BLOCK "$featup" 'git push'
expect BLOCK "$feat" "git -C $ontest push"
expect BLOCK "$feat" "git -C \"$ontest\" push"
expect BLOCK "$feat" "cd $ontest && git push"
expect BLOCK "$feat" "cd $ontest; git push origin HEAD"
expect BLOCK "$feat" 'git checkout main && git push'
expect BLOCK "$feat" 'git switch release && git push origin HEAD'
expect BLOCK "$feat" 'git branch -u origin/release && git push'
expect BLOCK "$feat" 'cd - && git push'
expect BLOCK "$feat" 'git -c push.default=matching push'
expect BLOCK "$feat" '(git push origin main)'
expect BLOCK "$feat" 'git push origin release&'
expect BLOCK "$feat" 'git push origin main>/dev/null'
expect BLOCK "$feat" 'git push origin release 2>&1 | tail -3'
expect BLOCK "$feat" 'git push origin main&&git checkout feat/x'
expect BLOCK "$feat" $'go test ./...\ngit push origin main'
expect BLOCK "$feat" 'make verify && git push origin HEAD:main'
# --- force pushes and skipped hooks
expect BLOCK "$feat" 'git push --force origin feat/x'
expect BLOCK "$feat" 'git push --force-with-lease origin feat/x'
expect BLOCK "$feat" 'git push -f origin feat/x'
expect BLOCK "$feat" 'git push -uf origin feat/x'
expect BLOCK "$feat" 'git push origin +feat/x'
expect BLOCK "$feat" 'git push --no-verify origin feat/x'
expect BLOCK "$feat" 'git commit --no-verify -m wip'
expect BLOCK "$feat" 'git commit -n -m wip'
expect BLOCK "$feat" 'git commit -anm wip'
expect BLOCK "$feat" 'SKIP_HOOKS=1 git commit -m wip'
# --- .githooks/pre-push has to be enabled before a push
hk="$tmp/hk"
git clone -q "$tmp/remote.git" "$hk" && git -C "$hk" switch -q -c feat/z && mkdir "$hk/.githooks" && : > "$hk/.githooks/pre-push"
expect BLOCK "$hk" 'git push -u origin feat/z'
expect BLOCK "$hk" 'git push'
expect allow "$hk" 'git config core.hooksPath .githooks'
expect allow "$hk" 'git config core.hooksPath'
expect BLOCK "$hk" 'git config core.hooksPath /dev/null'
git -C "$hk" config core.hooksPath .githooks
expect allow "$hk" 'git push -u origin feat/z'
expect BLOCK "$hk" 'git config --unset core.hooksPath'
expect BLOCK "$hk" 'git -c core.hooksPath=/dev/null push origin feat/z'
# --- credential files
expect BLOCK "$feat" 'cat .env'
expect BLOCK "$feat" 'cat conf/server.key'
# --- allowed
expect allow "$feat" 'git push'
expect allow "$feat" 'git push -u origin feat/x'
expect allow "$feat" 'git push origin HEAD'
expect allow "$feat" 'git push origin feat/release-fix'
expect allow "$feat" 'git push origin feat/x:staging' # staging is not a core branch
expect allow "$feat" 'git push origin merge/x-release'
expect allow "$feat" 'git push origin v1.2.3'
expect allow "$feat" 'git push origin feat/x 2>&1 | tail -3'
expect allow "$feat" "cd $feat && git push -u origin feat/x"
expect allow "$feat" 'git commit -m "never git push to main"'
expect allow "$feat" 'git commit -m "skip --force and -n flags in the docs"'
expect allow "$feat" 'git commit -m note'
expect allow "$feat" 'echo "git push origin main"'
expect allow "$feat" 'grep -rn "git push origin release" docs'
expect allow "$feat" 'git log --oneline -3 main'
expect allow "$feat" 'git diff origin/main...HEAD'
expect allow "$feat" 'cat .env.example'
expect allow "$feat" 'git status && go test ./...'

# --- without jq: git push / commit fail closed, everything else passes
nojq="$tmp/nojq-bin"
mkdir "$nojq"
for b in bash sed grep head cat dirname git; do ln -s "$(command -v "$b")" "$nojq/$b"; done
for pair in 'BLOCK|git push origin feat/x' 'allow|go test ./...'; do
  want=${pair%%|*} cmd=${pair#*|}
  printf '{"cwd":"%s","tool_input":{"command":"%s"}}' "$feat" "$cmd" | PATH="$nojq" bash "$hooks/guard-bash.sh" >/dev/null 2>&1
  rc=$? got=allow
  ((rc == 2)) && got=BLOCK
  count=$((count + 1))
  [[ "$got" == "$want" ]] || { fail=1; echo "FAIL guard-bash without jq: want $want, got $got for [$cmd]"; }
done

if [[ -f "$hooks/verify-on-stop.sh" ]]; then
# --- verify-on-stop: follows cwd, falls back to CLAUDE_PROJECT_DIR when cwd is unusable
mod="$tmp/mod"
mkdir "$mod" && (cd "$mod" && git init -q && printf 'module example.com/m\n\ngo 1.21\n' > go.mod && printf 'package m\n\nfunc broken( {\n' > m.go)
stop() { # stop <want exit> <json> [CLAUDE_PROJECT_DIR]
  local rc
  printf '%s' "$2" | CLAUDE_PROJECT_DIR="${3:-}" bash "$hooks/verify-on-stop.sh" >/dev/null 2>&1
  rc=$?
  count=$((count + 1))
  [[ "$rc" == "$1" ]] || { fail=1; echo "FAIL verify-on-stop: want exit $1, got $rc for $2 (CLAUDE_PROJECT_DIR=${3:-})"; }
}
stop 2 "{\"cwd\":\"$mod\",\"stop_hook_active\":false}"
stop 2 "{\"cwd\":\"$tmp/removed-worktree\",\"stop_hook_active\":false}" "$mod"
stop 0 "{\"cwd\":\"$mod\",\"stop_hook_active\":true}"
stop 0 "{\"cwd\":\"$feat\",\"stop_hook_active\":false}" "$mod"
# A package whose go:embed files were never built is skipped; one that is really broken still blocks.
printf 'package m\n\nimport "embed"\n\n//go:embed dist\nvar FS embed.FS\n' > "$mod/m.go"
stop 0 "{\"cwd\":\"$mod\",\"stop_hook_active\":false}"
printf 'package m\n\nvar X int = "s"\n' > "$mod/m.go"
stop 2 "{\"cwd\":\"$mod\",\"stop_hook_active\":false}"
# A go vet finding blocks only when it is in a changed file.
printf 'package m\n\nimport "fmt"\n\nfunc Old() { fmt.Printf("%%d", "s") }\n' > "$mod/old.go"
printf 'package m\n' > "$mod/m.go"
git -C "$mod" add -A && git -C "$mod" commit -q -m old
printf '\n// changed\n' >> "$mod/m.go"
stop 0 "{\"cwd\":\"$mod\",\"stop_hook_active\":false}"
printf '\n// changed\n' >> "$mod/old.go"
stop 2 "{\"cwd\":\"$mod\",\"stop_hook_active\":false}"
printf 'package m\n' > "$mod/old.go"
# A change in a nested module is checked in that module.
printf 'package m\n' > "$mod/m.go"
mkdir -p "$mod/tests/sub" && printf 'module example.com/sub\n\ngo 1.21\n' > "$mod/tests/sub/go.mod"
printf 'package sub\n\nvar X int = "s"\n' > "$mod/tests/sub/s.go"
stop 2 "{\"cwd\":\"$mod\",\"stop_hook_active\":false}"
printf 'package sub\n' > "$mod/tests/sub/s.go"
stop 0 "{\"cwd\":\"$mod\",\"stop_hook_active\":false}"
fi

# --- session-context: no hang and exit 0 without input
count=$((count + 1))
CLAUDE_PROJECT_DIR="$PWD" bash "$hooks/session-context.sh" < /dev/null >/dev/null 2>&1 || { fail=1; echo "FAIL session-context without input"; }

if ((fail)); then
  echo "Hook tests: FAILED ($count cases)"
  exit 1
fi
echo "Hook tests: all $count cases passed"

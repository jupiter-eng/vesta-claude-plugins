#!/usr/bin/env bash
# PreToolUse(Bash): block commands from Claude that are irreversible, leak credentials or bypass checks.
# Exit code 2 blocks the call and feeds stderr back to Claude as the reason (exit 1 does not block).
# This only constrains Claude, not people running the same commands in a terminal.
#
# It guards against mistakes, not against a determined bypass: shell is too rich to parse here (see
# "Hooks that run automatically" in .claude/CLAUDE.md). Server-side branch protection is the real
# boundary. Cases are pinned in .claude/scripts/test-hooks.sh.
input=$(cat)
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

block() {
  echo "Blocked: $1" >&2
  exit 2
}

if command -v jq >/dev/null; then
  cmd=$(jq -r '.tool_input.command // empty' <<< "$input")
else
  cmd="$input" # without jq, match against the raw JSON
fi

# Credential files (.env.example / .env.sample / .env.template are allowed)
if grep -qE '(^|[[:space:]/="'\''])\.env(\.[A-Za-z0-9_-]+)?([[:space:]"'\'';|&)]|$)' <<< "$cmd" &&
  ! grep -qE '\.env\.(example|sample|template)' <<< "$cmd"; then
  block "the command touches a .env file. Ask the user for the values you need instead of reading credential files."
fi
if grep -qE '\.(pem|key|p12)([[:space:]"'\'';|&)]|$)|id_(rsa|ed25519)' <<< "$cmd"; then
  block "the command touches a private key or certificate file."
fi

skip_msg="do not skip git hooks (--no-verify / SKIP_HOOKS / SKIP_LINT / core.hooksPath). Fix the cause of the failure, or ask the user whether to skip."
force_msg="force pushes are not allowed. Ask the user to rewrite history by hand if it is really needed."
if grep -qE '\bSKIP_(HOOKS|LINT)=' <<< "$cmd"; then
  block "$skip_msg"
fi

# Everything below parses git commands, which needs the command text that only jq extracts reliably.
if ! command -v jq >/dev/null; then
  if grep -qE '\bgit\b.*\b(push|commit)\b' <<< "$cmd"; then
    block "jq is required to check git push / commit commands safely; install jq."
  fi
  exit 0
fi

protected='^(main|release)$' # core branches; staging is a test-environment branch, not protected
dir=$(hook_field "$input" cwd) # where the command starts: the session's cwd (a worktree after EnterWorktree)
[[ -n "$dir" && -d "$dir" ]] || dir="$PWD"
dir_known=1 # 0 once a cd goes somewhere this script cannot resolve
switched=0  # 1 once an earlier part of the command changes the branch or its upstream

# check_push <dir> <args after "push">: block a push that lands on a protected branch.
check_push() {
  local d=$1 remote="" refs=() skip=0 x k current upstream ref dst root
  shift
  # The pre-push checks run only when core.hooksPath points at .githooks, which a new clone does not have
  root=$(git -C "$d" rev-parse --show-toplevel 2>/dev/null)
  if [[ -n "$root" && -f "$root/.githooks/pre-push" ]]; then
    x=$(git -C "$d" config core.hooksPath 2>/dev/null)
    [[ "$x" == .githooks || "$x" == "$root/.githooks" ]] ||
      block "the pre-push checks are not enabled in this clone. Run: git config core.hooksPath .githooks   then push again in a separate command."
  fi
  for x in "$@"; do
    if ((skip)); then skip=0 && continue; fi
    case "$x" in
      --all | --mirror | --branches) block "git push $x also pushes main / release; push your branch by name instead." ;;
      --force | --force=* | --force-with-lease | --force-with-lease=* | --force-if-includes) block "$force_msg" ;;
      --no-verify) block "$skip_msg" ;;
      -o | --push-option | --repo | --receive-pack | --exec) skip=1 ;; # the next word is this option's value
      --*) ;;
      -?*) # a cluster of short options such as -uf: f forces; o takes the rest, or the next word, as its value
        for ((k = 1; k < ${#x}; k++)); do
          case "${x:k:1}" in
            f) block "$force_msg (git push $x)" ;;
            o) ((k == ${#x} - 1)) && skip=1
               break ;;
          esac
        done ;;
      *) if [[ -z "$remote" ]]; then remote="$x"; else refs+=("$x"); fi ;;
    esac
  done

  current=$(git -C "$d" symbolic-ref --short -q HEAD 2>/dev/null)
  if ((${#refs[@]} == 0)); then
    ((switched)) && block "the command changes the branch or its upstream before a bare git push; push an explicit branch name in a separate command."
    ((dir_known)) && [[ -d "$d" ]] || block "cannot tell which checkout this bare git push runs in; push an explicit branch name."
    [[ "$current" =~ $protected ]] && block "the current branch is $current; a bare git push would push straight to it. Work on a feat/<name> branch and open a PR."
    upstream=$(git -C "$d" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null)
    [[ "${upstream#*/}" =~ $protected ]] && block "the upstream of $current is $upstream; a bare git push would push to it. Push with an explicit refspec to your own branch."
    return 0
  fi
  for ref in "${refs[@]}"; do
    [[ "$ref" == +* ]] && block "$force_msg ($ref)"
    [[ "$ref" == : ]] && block "the ':' refspec pushes every matching branch, main / release included; push your branch by name instead."
    dst="$ref"
    [[ "$ref" == *:* ]] && dst="${ref##*:}"
    [[ "$dst" == *'*'* ]] && block "a wildcard refspec ($ref) can push main / release; push your branch by name instead."
    if [[ "$dst" == HEAD || "$dst" == @ ]]; then
      ((switched)) && block "the command changes the branch before pushing HEAD; push an explicit branch name in a separate command."
      ((dir_known)) || block "cannot tell which checkout this push of HEAD runs in; push an explicit branch name."
      dst="$current"
    fi
    dst="${dst#refs/heads/}"
    [[ "$dst" =~ $protected ]] && block "pushing directly to $dst is not allowed ($ref); open a PR instead."
  done
  return 0
}

# check_commit <args after "commit">: block --no-verify / -n.
check_commit() {
  local x k skip=0
  for x in "$@"; do
    if ((skip)); then skip=0 && continue; fi
    case "$x" in
      --no-verify) block "$skip_msg" ;;
      -m | -F | -c | -C | -t | --message | --file | --author | --date | --template | --fixup | --squash | --cleanup | --trailer) skip=1 ;;
      --*) ;;
      -?*) # short cluster: n is --no-verify; m F c C t take the rest, or the next word, as their value
        for ((k = 1; k < ${#x}; k++)); do
          case "${x:k:1}" in
            n) block "$skip_msg" ;;
            m | F | c | C | t) ((k == ${#x} - 1)) && skip=1
               break ;;
          esac
        done ;;
    esac
  done
  return 0
}

# check_segment: one simple command, its words in WORDS (quotes removed, redirections dropped).
check_segment() {
  local w=("${WORDS[@]}") n i=0 t gdir x
  n=${#w[@]}
  ((n)) || return 0
  # Leading variable assignments and wrappers (GIT_DIR=x git ..., command git ..., env git ...)
  while ((i < n)) && [[ "${w[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= || "${w[i]}" =~ ^(command|exec|nohup|time|env|sudo)$ ]]; do
    ((i++))
  done
  ((i < n)) || return 0
  case "${w[i]}" in
    cd | pushd)
      t="${w[i + 1]:-}"
      if [[ -z "$t" || "$t" == "~" ]]; then
        dir="$HOME"
      elif [[ "$t" == - || "$t" == *'$'* || "$t" == *'`'* ]]; then
        dir_known=0
      else
        [[ "$t" == "~/"* ]] && t="$HOME/${t#\~/}"
        [[ "$t" == /* ]] || t="$dir/$t"
        dir="$t"
      fi
      return 0 ;;
    git | */git) ;;
    *) return 0 ;;
  esac
  ((i++))
  gdir="$dir"
  # git's own options before the subcommand
  while ((i < n)) && [[ "${w[i]}" == -* ]]; do
    case "${w[i]}" in
      -C)
        t="${w[i + 1]:-}"
        [[ "$t" == /* ]] || t="$gdir/$t"
        gdir="$t"
        i=$((i + 2)) ;;
      -c)
        [[ "${w[i + 1]:-}" =~ ^core\.[hH][oO][oO][kK][sS][pP][aA][tT][hH] ]] && block "$skip_msg"
        [[ "${w[i + 1]:-}" =~ ^(push|remote|branch)\. ]] && block "overriding push / remote / branch configuration on the command line can redirect a push; push an explicit branch name without -c."
        i=$((i + 2)) ;;
      --git-dir | --work-tree | --namespace | --config-env) i=$((i + 2)) ;;
      *) ((i++)) ;;
    esac
  done
  case "${w[i]:-}" in
    push) check_push "$gdir" "${w[@]:i+1}" ;;
    commit) check_commit "${w[@]:i+1}" ;;
    config) # core.hooksPath may only be read, or set to .githooks
      x=" ${w[*]:i+1} "
      if grep -qiE ' core\.hookspath ' <<< "$x" && ! grep -qiE ' core\.hookspath (\.githooks )?$' <<< "$x"; then block "$skip_msg"; fi
      grep -qiE ' (--unset|--unset-all|unset) .*core\.hookspath' <<< "$x" && block "$skip_msg" ;;
    checkout | switch) switched=1 ;;
    branch)
      for x in "${w[@]:i+1}"; do
        [[ "$x" == -u || "$x" == --set-upstream-to* || "$x" == --track* ]] && switched=1
      done ;;
  esac
  return 0
}

# A small shell lexer: splits the command into simple commands at ; & | ( ) and newlines outside
# quotes, keeps quoted text as part of one word, and drops redirections (2>&1, >/dev/null, <<EOF)
# together with their target. Backslash escapes and $(...) nesting are not modelled.
WORDS=()
cur="" have=0 redir=0 quote=""
flush_word() {
  if ((have)) || [[ -n "$cur" ]]; then
    if ((redir)); then redir=0; else WORDS+=("$cur"); fi
  fi
  cur="" have=0
}
for ((p = 0; p < ${#cmd}; p++)); do
  c="${cmd:p:1}"
  if [[ -n "$quote" ]]; then
    if [[ "$c" == "$quote" ]]; then quote=""; else cur+="$c"; fi
    continue
  fi
  case "$c" in
    \" | \') quote="$c" have=1 ;;
    ' ' | $'\t') flush_word ;;
    ';' | '&' | '|' | '(' | ')' | $'\n')
      flush_word
      check_segment
      WORDS=() ;;
    '<' | '>')
      [[ "$cur" =~ ^[0-9]+$ ]] && cur="" # the fd number in 2>
      flush_word
      while [[ "${cmd:p+1:1}" == [\<\>\&-] ]]; do ((p++)); done
      redir=1 ;;
    *) cur+="$c" ;;
  esac
done
flush_word
check_segment
exit 0

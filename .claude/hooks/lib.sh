#!/usr/bin/env bash
# Shared helpers for the hooks in this directory; source it, do not run it.

# hook_field <json> <key>: the first top-level string value of <key> in the hook input.
# Uses jq when present; otherwise the first "<key>": "<value>" occurrence (no JSON unescaping).
hook_field() {
  if command -v jq >/dev/null; then
    jq -r --arg k "$2" '.[$k] // empty' <<< "$1" 2>/dev/null
  else
    grep -oE "\"$2\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" <<< "$1" | head -1 |
      sed -E "s/^\"$2\"[[:space:]]*:[[:space:]]*\"//; s/\"\$//"
  fi
}

# hook_repo_root <json>: print the root of the checkout the session is working in.
# The input's cwd is the session's current directory (the worktree after EnterWorktree), while
# CLAUDE_PROJECT_DIR keeps pointing at the directory the session started in, so cwd comes first.
# A cwd that no longer exists or is outside a git work tree falls back to CLAUDE_PROJECT_DIR.
# Returns 1 when neither is inside a git work tree.
hook_repo_root() {
  local cwd dir root
  cwd=$(hook_field "$1" cwd)
  for dir in "$cwd" "${CLAUDE_PROJECT_DIR:-}"; do
    [[ -n "$dir" && -d "$dir" ]] || continue
    if root=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null); then
      echo "$root"
      return 0
    fi
  done
  return 1
}

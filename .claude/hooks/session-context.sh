#!/usr/bin/env bash
# SessionStart (startup, resume, /clear and after compaction): plain stdout is added to Claude's context.
#   1. The headings of .claude/lessons.md (headings only; bodies are read on demand), at most 30
#   2. A reminder to run /rules-audit when the date in .claude/rules-reviewed-at is over 30 days old
# Output over 10,000 characters is cut to a short preview, so keep it small.
# Claude Code pipes the hook input; when run by hand from a terminal there is none, so do not wait for it.
input=""
[[ -t 0 ]] || input=$(cat)
# Read the checkout the session is working in (see hook_repo_root in lib.sh).
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
root=$(hook_repo_root "$input") || root="${CLAUDE_PROJECT_DIR:-.}"
cd "$root" || exit 0

lessons=.claude/lessons.md
if [[ -f "$lessons" ]]; then
  titles=$(awk '/^<!-- Entries below/ {on=1; next} on && /^## / {sub(/^## /, ""); print "- " $0}' "$lessons" | head -30)
  if [[ -n "$titles" ]]; then
    echo "[Project lessons index] from .claude/lessons.md; read the full entry when one is relevant:"
    echo "$titles"
    echo
  fi
fi

stamp=.claude/rules-reviewed-at
max_days=30
if [[ -f "$stamp" ]]; then
  last=$(tr -d '[:space:]' < "$stamp")
  last_ts=$(date -j -f %Y-%m-%d "$last" +%s 2>/dev/null || date -d "$last" +%s 2>/dev/null)
  if [[ -n "$last_ts" ]]; then
    days=$(( ($(date +%s) - last_ts) / 86400 ))
    if (( days > max_days )); then
      echo "[Rules review reminder] The last review (${last}) was ${days} days ago, more than ${max_days}. Remind the user at the start of your reply to run /rules-audit; do not run it unasked, and skip the reminder if the task is urgent."
    fi
  fi
else
  echo "[Rules review reminder] ${stamp} not found: the rules have never been reviewed. Remind the user at the start of your reply to run /rules-audit."
fi
exit 0

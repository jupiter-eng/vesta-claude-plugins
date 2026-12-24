#!/usr/bin/env bash
# Every local check of this repository.
# Usage: .claude/scripts/verify.sh
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
status=0
run() { # run <name> <command...>
  local name=$1 out
  shift
  if out=$("$@" 2>&1); then echo "  pass  $name"; else echo "  FAIL  $name"; tail -40 <<< "$out" | sed 's/^/      | /'; status=1; fi
}

while IFS= read -r f; do run "JSON: $f" jq empty "$f"; done < <(git ls-files '*.json')
if command -v claude >/dev/null; then run "claude plugin validate" claude plugin validate .; else echo "  skip  claude plugin validate (claude is not on PATH)"; fi

run "hook tests" .claude/scripts/test-hooks.sh
((status)) && echo "FAILED" || echo "All checks passed"
exit "$status"

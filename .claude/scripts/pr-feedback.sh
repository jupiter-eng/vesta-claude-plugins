#!/usr/bin/env bash
# Collect unhandled review-bot feedback on a PR and count fix rounds (used by /pr-watch).
# Deciding whether and how to change code is Claude's job; this script only provides deterministic
# data and the round cap.
#
# Usage:
#   .claude/scripts/pr-feedback.sh status [PR]           JSON: PR state, CI, rounds, pending bot feedback
#   .claude/scripts/pr-feedback.sh round <PR>            start a fix round; exit 3 when the cap is reached
#   .claude/scripts/pr-feedback.sh handled <PR> <id>...  mark feedback handled (fixed, or answered without a change)
#
# Environment:
#   PR_WATCH_MAX_ROUNDS  fix rounds per PR (default 3)
#   REVIEW_BOTS          bot logins to read, comma-separated. Default: github-actions, because the
#                        shared AI review (ai-review.yml) posts as github-actions[bot].
#                        Set it to "*" to read every bot except dependabot / renovate / codecov.
#   GH_REPO              owner/repo; default is the current repository
# State lives in .claude/pr-watch/<PR>.json (gitignored).
#
# Review and issue comments are identified by id + updatedAt, so a summary the bot edits in place
# (a sticky summary) becomes pending again after each edit.
set -euo pipefail

max_rounds="${PR_WATCH_MAX_ROUNDS:-3}"
state_dir="${PR_WATCH_DIR:-.claude/pr-watch}"
review_bots="${REVIEW_BOTS:-github-actions}"
ignored_bots='^(dependabot|renovate|codecov)'

die() { echo "$*" >&2; exit 1; }
command -v gh >/dev/null || die "gh is required"
command -v jq >/dev/null || die "jq is required"

state_file() { echo "$state_dir/$1.json"; }
load_state() {
  local f; f=$(state_file "$1")
  if [[ -f "$f" ]]; then cat "$f"; else echo '{"rounds":0,"handled":[]}'; fi
}
save_state() { mkdir -p "$state_dir"; printf '%s\n' "$2" > "$(state_file "$1")"; }

cmd_status() {
  local pr="${1:-}"
  [[ -n "$pr" ]] || pr=$(gh pr view --json number -q .number) || die "The current branch has no PR; give a PR number"
  local repo owner name
  repo="${GH_REPO:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"
  owner="${repo%/*}"; name="${repo#*/}"

  local data
  data=$(gh api graphql -F owner="$owner" -F name="$name" -F number="$pr" -f query='
    query($owner: String!, $name: String!, $number: Int!) {
      repository(owner: $owner, name: $name) {
        pullRequest(number: $number) {
          number state url isDraft headRefName mergeable
          reviewThreads(first: 100) {
            nodes {
              id isResolved isOutdated path line
              comments(first: 1) { nodes { databaseId author { login __typename } body url } }
            }
          }
          reviews(last: 30) { nodes { databaseId updatedAt author { login __typename } state body url } }
          comments(last: 30) { nodes { databaseId updatedAt author { login __typename } body url } }
        }
      }
    }')

  local checks
  checks=$(gh pr checks "$pr" --json name,bucket,link 2>/dev/null || echo '[]')

  jq -n \
    --argjson d "$data" --argjson checks "$checks" --argjson state "$(load_state "$pr")" \
    --arg bots "$review_bots" --arg ignored "$ignored_bots" --argjson max "$max_rounds" '
    def is_review_bot:
      (.__typename == "Bot") and
      (if $bots == "*" then (.login | test($ignored) | not)
       else (.login as $l | $bots | split(",") | map(gsub("\\s|\\[bot\\]"; "")) | index($l) != null) end);
    def trim: if length > 1500 then .[0:1500] + "... (truncated, see url)" else . end;
    ($d.data.repository.pullRequest) as $p
    | ($state.handled) as $handled
    | ([ $p.reviewThreads.nodes[]
         | select(.isResolved | not) | select(.isOutdated | not)
         | . as $t | .comments.nodes[0]
         | select(.author | is_review_bot)
         | {id: ("t" + (.databaseId | tostring)), kind: "inline", threadId: $t.id, commentId: .databaseId,
            author: .author.login, path: $t.path, line: $t.line, body: (.body | trim), url} ]
       + [ $p.reviews.nodes[]
           | select(.author | is_review_bot) | select((.body // "") != "")
           | {id: ("r" + (.databaseId | tostring) + "@" + .updatedAt), kind: "review", author: .author.login,
              state, body: (.body | trim), url} ]
       + [ $p.comments.nodes[]
           | select(.author | is_review_bot)
           | {id: ("c" + (.databaseId | tostring) + "@" + .updatedAt), kind: "comment", author: .author.login,
              body: (.body | trim), url} ])
      | map(select(.id as $i | $handled | index($i) | not)) as $pending
    | ($checks | map(select(.bucket == "fail")) | map({name, link})) as $failing
    | ($checks | map(select(.bucket == "pending")) | length) as $running
    | {
        pr: {number: $p.number, state: $p.state, url: $p.url, branch: $p.headRefName,
             isDraft: $p.isDraft, mergeable: $p.mergeable},
        checks: {failing: $failing, pending: $running, total: ($checks | length)},
        rounds: {used: $state.rounds, max: $max},
        pending: $pending,
        next: (if $p.state != "OPEN" then "stop: the PR is \($p.state)"
               elif ($pending | length) == 0 and ($failing | length) == 0 and $running == 0 then "done: no pending feedback and CI has finished"
               elif ($pending | length) == 0 and ($failing | length) == 0 then "wait: CI or the review bot is still running"
               elif $state.rounds >= $max then "limit: all \($max) fix rounds used; stop and hand over to a human"
               else "fix: there is pending feedback or a failing check" end)
      }'
}

cmd_round() {
  local pr="${1:?usage: round <PR>}" state used
  state=$(load_state "$pr"); used=$(jq .rounds <<< "$state")
  if (( used >= max_rounds )); then
    echo "PR #$pr has used all $max_rounds fix rounds (PR_WATCH_MAX_ROUNDS); stop and hand over to a human." >&2
    exit 3
  fi
  save_state "$pr" "$(jq '.rounds += 1' <<< "$state")"
  echo "PR #$pr: starting fix round $((used + 1))/$max_rounds"
}

cmd_handled() {
  local pr="${1:?usage: handled <PR> <id>...}"; shift
  (( $# > 0 )) || die "give at least one feedback id"
  local ids; ids=$(printf '%s\n' "$@" | jq -R . | jq -s .)
  save_state "$pr" "$(load_state "$pr" | jq --argjson ids "$ids" '.handled = (.handled + $ids | unique)')"
  echo "Marked $# feedback item(s) handled"
}

case "${1:-}" in
  status) shift; cmd_status "$@" ;;
  round) shift; cmd_round "$@" ;;
  handled) shift; cmd_handled "$@" ;;
  *) sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac

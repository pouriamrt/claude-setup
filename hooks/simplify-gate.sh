#!/usr/bin/env bash
# Stop hook: non-blocking reminder when the session's UNREVIEWED churn
# (total diff since baseline minus acked-at-last-/simplify-or-/review) meets
# or exceeds THRESHOLD lines. Emits Claude Code hook JSON:
#   {}                                              -> silent
#   {"systemMessage":"..."}                         -> reminder, session still ends

set -euo pipefail

input=$(cat)        # Drain stdin; payload unused but protocol requires read.
: "$input"
THRESHOLD=20

work_dir="${CLAUDE_WORKING_DIRECTORY:-${PWD:-}}"
if [[ -n "${work_dir:-}" ]] && [[ -d "$work_dir" ]]; then
  cd "$work_dir"
fi

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo '{}'
  exit 0
fi

# shellcheck disable=SC1091
source "$(dirname "$0")/simplify-gate-lib.sh"

repo_key=$(simplify_gate_repo_key)
tmpdir=$(simplify_gate_tmpdir)

baseline_file="${tmpdir}/claude-baseline-${repo_key}"
acked_file="${tmpdir}/claude-acked-${repo_key}"
rearm_sentinel="${tmpdir}/claude-rearm-pending-${repo_key}"

# If the most recent UserPromptSubmit flagged a /simplify or /review, ack the
# *post-command* total now and stay silent this turn. This is the trailing-edge
# half of the re-arm: the leading edge only records intent.
if [[ -f "$rearm_sentinel" ]]; then
  simplify_gate_total "$baseline_file" > "$acked_file"
  rm -f "$rearm_sentinel"
  echo '{}'
  exit 0
fi

acked=0
if [[ -f "$acked_file" ]]; then
  acked=$(cat "$acked_file")
fi

total=$(simplify_gate_total "$baseline_file")
effective=$((total - acked))

if [[ "$effective" -lt "$THRESHOLD" ]]; then
  echo '{}'
  exit 0
fi

printf '{"systemMessage":"Reminder: %d unreviewed lines this session (threshold: %d). Consider running /code-review, or dispatching a code-reviewer agent."}\n' \
  "$effective" "$THRESHOLD"

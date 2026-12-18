#!/usr/bin/env bash
# Stop hook: non-blocking reminder when the session's UNREVIEWED churn
# (total diff since baseline minus acked-at-last-/simplify-or-/review) meets
# or exceeds THRESHOLD lines. Emits Claude Code hook JSON:
#   {}                                              -> silent
#   {"systemMessage":"..."}                         -> reminder, session still ends

set -euo pipefail

IFS= read -r -d '' _ || true  # Drain stdin; payload unused but protocol requires read.
THRESHOLD=20

work_dir="${CLAUDE_WORKING_DIRECTORY:-${PWD:-}}"
if [[ -n "${work_dir:-}" ]] && [[ -d "$work_dir" ]]; then
  cd "$work_dir"
fi

# shellcheck disable=SC1091
source "${BASH_SOURCE[0]%/*}/simplify-gate-lib.sh"
if ! simplify_gate_load; then
  echo '{}'
  exit 0
fi

# If the most recent UserPromptSubmit flagged a /simplify or /review, ack the
# *post-command* total now and stay silent this turn. This is the trailing-edge
# half of the re-arm: the leading edge only records intent.
if [[ -f "$rearm_sentinel" ]]; then
  simplify_gate_total
  printf '%s' "$total" > "$acked_file"
  rm -f "$rearm_sentinel"
  echo '{}'
  exit 0
fi

simplify_gate_effective
if [[ "$effective" -lt "$THRESHOLD" ]]; then
  echo '{}'
  exit 0
fi

printf '{"systemMessage":"Reminder: %d unreviewed lines this session (threshold: %d). Consider running /code-review, or dispatching a code-reviewer agent."}\n' \
  "$effective" "$THRESHOLD"

#!/usr/bin/env bash
# SessionStart hook: snapshot HEAD as baseline and seed acked-total with the
# repo's current uncommitted churn, so pre-existing work is
# implicitly acknowledged and does not trigger the Stop-gate block.

set -euo pipefail

work_dir="${CLAUDE_WORKING_DIRECTORY:-${PWD:-}}"
if [[ -n "${work_dir:-}" ]] && [[ -d "$work_dir" ]]; then
  cd "$work_dir"
fi

# shellcheck disable=SC1091
source "${BASH_SOURCE[0]%/*}/simplify-gate-lib.sh"
simplify_gate_load || exit 0

# Drop any stale rearm sentinel from a prior session so the new session's
# first Stop doesn't accidentally re-ack on no work.
rm -f "$rearm_sentinel"

# Snapshot baseline HEAD.
printf '%s' "$head" > "$baseline_file"

# Seed acked with current churn (pre-existing work implicitly acknowledged).
# At SessionStart, committed_since_baseline == 0 because baseline == HEAD,
# so this equals uncommitted tracked changes.
simplify_gate_total
printf '%s' "$total" > "$acked_file"

exit 0

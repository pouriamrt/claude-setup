#!/usr/bin/env bash
# SessionStart hook: snapshot HEAD as baseline and seed acked-total with the
# repo's current uncommitted+untracked churn, so pre-existing work is
# implicitly acknowledged and does not trigger the Stop-gate block.

set -euo pipefail

work_dir="${CLAUDE_WORKING_DIRECTORY:-${PWD:-}}"
if [[ -n "${work_dir:-}" ]] && [[ -d "$work_dir" ]]; then
  cd "$work_dir"
fi

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  exit 0
fi

# shellcheck disable=SC1091
source "$(dirname "$0")/simplify-gate-lib.sh"

repo_key=$(simplify_gate_repo_key)
tmpdir=$(simplify_gate_tmpdir)

baseline_file="${tmpdir}/claude-baseline-${repo_key}"
acked_file="${tmpdir}/claude-acked-${repo_key}"
stale_sentinel="${tmpdir}/claude-simplify-${repo_key}"
rearm_sentinel="${tmpdir}/claude-rearm-pending-${repo_key}"

# Courtesy cleanup: prior-design sentinel is no longer read.
rm -f "$stale_sentinel"

# Drop any stale rearm sentinel from a prior session so the new session's
# first Stop doesn't accidentally re-ack on no work.
rm -f "$rearm_sentinel"

# Snapshot baseline HEAD.
baseline=$(git rev-parse HEAD 2>/dev/null || echo "")
printf '%s' "$baseline" > "$baseline_file"

# Seed acked with current churn (pre-existing work implicitly acknowledged).
# At SessionStart, committed_since_baseline == 0 because baseline == HEAD,
# so this equals uncommitted + untracked.
simplify_gate_total "$baseline_file" > "$acked_file"

exit 0

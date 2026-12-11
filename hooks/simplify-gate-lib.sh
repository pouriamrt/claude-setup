#!/usr/bin/env bash
# Shared helpers for simplify-gate hooks.
# Source this file; callers use the functions below.
# No `set` directives here — inherits caller's shell options.

# Windows-safe repo identifier derived from repo root path.
# Example: "C:/Users/<you>/myrepo" -> "C-Users-<you>-myrepo"
simplify_gate_repo_key() {
  git rev-parse --show-toplevel 2>/dev/null | tr '/' '-' | tr ':' '-' | sed 's/^-//'
}

# Print the hook state tmpdir (respects $TEMP then $TMPDIR then /tmp).
simplify_gate_tmpdir() {
  printf '%s' "${TEMP:-${TMPDIR:-/tmp}}"
}

# Compute total session churn: committed-since-baseline + uncommitted tracked
# changes. Metric: insertions + deletions reported by git numstat.
#
# Untracked files are intentionally excluded — counting them required a
# per-file `wc -l` shell-out which was slow on Windows Git Bash and could
# blow short hook timeouts. To include a brand-new file, run `git add -N`
# (intent-to-add) so it shows up in `git diff --numstat HEAD`.
#
# Binary files appear as `-` in numstat; the awk guard skips them.
#
# Args:
#   $1 — path to the baseline SHA file (contents used as git rev for diff)
#
# Prints a single integer to stdout.
simplify_gate_total() {
  local baseline_file="$1"
  local baseline=""
  if [[ -f "$baseline_file" ]]; then
    baseline=$(cat "$baseline_file")
  fi

  local committed=0
  if [[ -n "$baseline" ]] && git rev-parse "$baseline" >/dev/null 2>&1; then
    committed=$(git diff --numstat "$baseline" HEAD 2>/dev/null \
      | awk '$1 != "-" {ins+=$1; del+=$2} END {print ins+del+0}')
  fi

  local uncommitted=0
  if git rev-parse HEAD >/dev/null 2>&1; then
    uncommitted=$(git diff --numstat HEAD 2>/dev/null \
      | awk '$1 != "-" {ins+=$1; del+=$2} END {print ins+del+0}')
  fi

  printf '%s' $((committed + uncommitted))
}

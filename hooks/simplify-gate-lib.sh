#!/usr/bin/env bash
# Shared helpers for simplify-gate hooks. Source this file.
# No `set` directives here: inherits the caller's shell options.
#
# Results come back in variables, not on stdout: every $(...) forks, and a fork
# costs 30-75 ms on Windows Git Bash. These hooks run on every prompt and every stop.

# Sets: head, baseline_file, acked_file, rearm_sentinel. Returns 1 outside a git work tree.
# `head` is empty in a repo without commits.
simplify_gate_load() {
  local out top prefix repo_key
  out=$(git rev-parse --show-toplevel HEAD 2>/dev/null) || true
  [[ -n "$out" ]] || return 1
  top=${out%%$'\n'*}
  head=${out#*$'\n'}
  [[ "$head" =~ ^[0-9a-f]{40,64}$ ]] || head=""

  # Windows-safe repo key, e.g. "C:/code/myrepo" -> "C--code-myrepo"
  repo_key=${top//[\/:]/-}
  repo_key=${repo_key#-}
  prefix="${TEMP:-${TMPDIR:-/tmp}}/claude"
  baseline_file="${prefix}-baseline-${repo_key}"
  acked_file="${prefix}-acked-${repo_key}"
  rearm_sentinel="${prefix}-rearm-pending-${repo_key}"
}

# Adds the insertions + deletions of `git diff "$@"` to `total`. Binary files count as 0.
simplify_gate_add_diff() {
  local stat
  stat=$(LC_ALL=C git diff --shortstat "$@" 2>/dev/null) || true
  if [[ "$stat" =~ ([0-9]+)\ insertion ]]; then total=$((total + BASH_REMATCH[1])); fi
  if [[ "$stat" =~ ([0-9]+)\ deletion ]]; then total=$((total + BASH_REMATCH[1])); fi
}

# Sets `total`: session churn, committed since the baseline plus uncommitted tracked changes.
#
# Untracked files are intentionally excluded. To include a brand-new file, run
# `git add -N` (intent-to-add) so it shows up in `git diff HEAD`.
simplify_gate_total() {
  local baseline=""
  total=0
  [[ -n "$head" ]] || return 0
  # `read` fails on a file without a trailing newline but still fills the variable.
  if [[ -f "$baseline_file" ]]; then read -r baseline < "$baseline_file" || true; fi
  if [[ -n "$baseline" && "$baseline" != "$head" ]]; then
    simplify_gate_add_diff "$baseline" HEAD
  fi
  simplify_gate_add_diff HEAD
}

# Sets `effective`: churn not yet acknowledged by a review.
simplify_gate_effective() {
  local acked=0
  if [[ -f "$acked_file" ]]; then read -r acked < "$acked_file" || true; fi
  simplify_gate_total
  effective=$((total - ${acked:-0}))
}

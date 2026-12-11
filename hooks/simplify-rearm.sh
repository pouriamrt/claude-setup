#!/usr/bin/env bash
# UserPromptSubmit hook with two responsibilities:
#
# 1) Re-arm intent: when the user submits /simplify, /review, or a
#    plugin-namespaced equivalent, drop a sentinel file. The Stop hook
#    consumes it to ack the *post-command* total so churn produced by the
#    command itself doesn't get counted as "unreviewed".
#
# 2) Remind (non-blocking): on any other prompt, if effective unreviewed
#    churn meets the threshold, append a reminder to the prompt via
#    `hookSpecificOutput.additionalContext` so the model actually sees it.
#    This does NOT block the prompt — it just adds context.

set -euo pipefail

input=$(cat)
THRESHOLD=20

work_dir="${CLAUDE_WORKING_DIRECTORY:-${PWD:-}}"
if [[ -n "${work_dir:-}" ]] && [[ -d "$work_dir" ]]; then
  cd "$work_dir"
fi

# Repo check first: outside git this hook costs one git call and nothing else.
if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  exit 0
fi
command -v jq >/dev/null 2>&1 || exit 0

# jq, not python: this runs on every prompt, and Python spawns were the bulk of its cost.
prompt=$(jq -r '.prompt // empty' <<< "$input" 2>/dev/null || true)

# shellcheck disable=SC1091
source "$(dirname "$0")/simplify-gate-lib.sh"

repo_key=$(simplify_gate_repo_key)
tmpdir=$(simplify_gate_tmpdir)

baseline_file="${tmpdir}/claude-baseline-${repo_key}"
acked_file="${tmpdir}/claude-acked-${repo_key}"

# --- Re-arm path: /simplify or /review acknowledges current state. ---
# Trailing char must be whitespace or end-of-string so /simplify-skip,
# /reviewer, etc. don't match. Optional `<plugin>:` prefix covers
# namespaced commands like /code-review:code-review.
#
# We DON'T ack the total here — UserPromptSubmit fires *before* the command
# runs, so any churn the command itself produces would get counted as
# "unreviewed" on the next Stop. Instead, drop a sentinel and let the Stop
# hook ack the post-command total.
rearm_sentinel="${tmpdir}/claude-rearm-pending-${repo_key}"
if [[ "$prompt" =~ ^/([a-z0-9_-]+:)?(simplify|code-simplifier|review|code-review|review-pr|requesting-code-review)([[:space:]]|$) ]]; then
  : > "$rearm_sentinel"
  exit 0
fi

# --- Reminder path: inject non-blocking context if threshold exceeded. ---
acked=0
if [[ -f "$acked_file" ]]; then
  acked=$(cat "$acked_file")
fi
total=$(simplify_gate_total "$baseline_file")
effective=$((total - acked))

if [[ "$effective" -lt "$THRESHOLD" ]]; then
  exit 0
fi

# Emit additionalContext via the documented UserPromptSubmit hook output.
# JSON is built with jq (--arg) to handle escaping safely.
msg="[simplify-gate] ${effective} unreviewed lines have accumulated this session (threshold: ${THRESHOLD}). When the current task reaches a natural stopping point, consider running /code-review, or dispatching a code-reviewer agent. This is a non-blocking reminder."
jq -nc --arg msg "$msg" '{hookSpecificOutput: {hookEventName: "UserPromptSubmit", additionalContext: $msg}}'

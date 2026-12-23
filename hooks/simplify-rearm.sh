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

# `read`, not cat (a process) or $(</dev/stdin) (fails on Windows when a native program owns the pipe).
IFS= read -r -d '' input || true
THRESHOLD=20

work_dir="${CLAUDE_WORKING_DIRECTORY:-${PWD:-}}"
if [[ -n "${work_dir:-}" ]] && [[ -d "$work_dir" ]]; then
  cd "$work_dir"
fi

# shellcheck disable=SC1091
source "${BASH_SOURCE[0]%/*}/simplify-gate-lib.sh"
simplify_gate_load || exit 0

# --- Re-arm path: /simplify or /review acknowledges current state. ---
# The command must be followed by whitespace or end-of-string so /simplify-skip,
# /reviewer, etc. don't match. Optional `<plugin>:` prefix covers
# namespaced commands like /code-review:code-review.
# Matched on the raw JSON to save a jq process: whitespace is a space or \n \r \t,
# end-of-string is the closing quote. Quotes inside a prompt arrive escaped, so
# `"prompt":"` can only be the real key.
#
# We DON'T ack the total here — UserPromptSubmit fires *before* the command
# runs, so any churn the command itself produces would get counted as
# "unreviewed" on the next Stop. Instead, drop a sentinel and let the Stop
# hook ack the post-command total.
review_re='"prompt"[[:space:]]*:[[:space:]]*"/([a-z0-9_-]+:)?(simplify|code-simplifier|review|code-review|spec-review|review-pr|requesting-code-review)( |"|\\[nrt])'
if [[ "$input" =~ $review_re ]]; then
  : > "$rearm_sentinel"
  exit 0
fi

# --- Reminder path: inject non-blocking context if threshold exceeded. ---
simplify_gate_effective
if [[ "$effective" -lt "$THRESHOLD" ]]; then
  exit 0
fi

# Only integers are interpolated, so the JSON needs no escaping.
printf '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":"[simplify-gate] %d unreviewed lines have accumulated this session (threshold: %d). When the current task reaches a natural stopping point, consider running /code-review, or dispatching a code-reviewer agent. This is a non-blocking reminder."}}\n' \
  "$effective" "$THRESHOLD"

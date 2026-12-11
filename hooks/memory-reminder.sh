#!/usr/bin/env bash
# UserPromptSubmit hook: at most once per INTERVAL per project, remind Claude
# to update its persistent project memory. Silent (no output) otherwise.
INTERVAL="${MEMORY_REMINDER_INTERVAL:-1800}"  # seconds, default 30 min

input=$(cat)
cwd=$(printf '%s' "$input" | jq -r '.cwd // "unknown"' 2>/dev/null) || cwd="unknown"
key=$(printf '%s' "$cwd" | tr -c 'A-Za-z0-9' '-')

state_dir="$HOME/.claude/hooks/.memory-reminder"
mkdir -p "$state_dir"
stamp="$state_dir/$key"

now=$(date +%s)
last=0
[ -f "$stamp" ] && last=$(cat "$stamp" 2>/dev/null || echo 0)

if [ $((now - last)) -ge "$INTERVAL" ]; then
  echo "$now" > "$stamp"
  cat <<'EOF'
{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":"Periodic memory check: if this session has produced durable project knowledge (goals, decisions, constraints, gotchas, user preferences) not yet saved, update the persistent memory directory now — write/update the relevant memory file and its MEMORY.md index line. If nothing new, ignore this and continue."},"suppressOutput":true}
EOF
fi

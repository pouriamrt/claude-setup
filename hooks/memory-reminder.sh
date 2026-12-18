#!/usr/bin/env bash
# UserPromptSubmit hook: at most once per INTERVAL per project, remind Claude
# to update its persistent project memory. Silent (no output) otherwise.
# Bash builtins only on the silent path: it runs on every prompt, and process
# starts are slow on Windows.
INTERVAL="${MEMORY_REMINDER_INTERVAL:-1800}"  # seconds, default 30 min

# `read`, not cat (a process) or $(</dev/stdin) (fails on Windows when a native program owns the pipe).
IFS= read -r -d '' input || true
key="unknown"
cwd_re='"cwd"[[:space:]]*:[[:space:]]*"([^"]+)"'
[[ "$input" =~ $cwd_re ]] && key=${BASH_REMATCH[1]//\\\\/-}  # JSON doubles backslashes
key=${key//[^A-Za-z0-9]/-}

state_dir="$HOME/.claude/hooks/.memory-reminder"
[ -d "$state_dir" ] || mkdir -p "$state_dir"
stamp="$state_dir/$key"

now=${EPOCHSECONDS:-$(date +%s)}  # EPOCHSECONDS needs bash 5; macOS ships 3.2
last=0
[ -f "$stamp" ] && read -r last < "$stamp"
[[ "$last" =~ ^[0-9]+$ ]] || last=0

if [ $((now - last)) -ge "$INTERVAL" ]; then
  echo "$now" > "$stamp"
  cat <<'EOF'
{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":"Periodic memory check: if this session has produced durable project knowledge (goals, decisions, constraints, gotchas, user preferences) not yet saved, update the persistent memory directory now — write/update the relevant memory file and its MEMORY.md index line. If nothing new, ignore this and continue."},"suppressOutput":true}
EOF
fi

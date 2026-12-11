#!/usr/bin/env bash
# Claude Code status line — modern, clean aesthetic

input=$(cat)

cwd=$(echo "$input"        | jq -r '.workspace.current_dir // .cwd // ""')
model=$(echo "$input"      | jq -r '.model.display_name // ""')
session_id=$(echo "$input" | jq -r '.session_id // ""')
used_pct=$(echo "$input"   | jq -r '.context_window.used_percentage // empty')
rate_5h=$(echo "$input"       | jq -r '.rate_limits.five_hour.used_percentage // empty')
rate_5h_reset=$(echo "$input" | jq -r '.rate_limits.five_hour.resets_at // empty')
rate_7d=$(echo "$input"       | jq -r '.rate_limits.seven_day.used_percentage // empty')

# ── ANSI palette ────────────────────────────────────────────────────────────
RESET='\033[0m'
BOLD='\033[1m'
DIM='\033[2m'

# Foreground colors (256-color)
LAVENDER='\033[38;5;183m'   # soft purple  — model name
MINT='\033[38;5;114m'       # muted green  — git branch
PEACH='\033[38;5;216m'      # warm orange  — task text
STEEL='\033[38;5;110m'      # steel blue   — separators / labels
WHITE='\033[38;5;255m'      # near-white   — primary text

CTX_GREEN='\033[38;5;114m'
CTX_YELLOW='\033[38;5;220m'
CTX_RED='\033[38;5;203m'

QUOTA_LABEL='\033[38;5;110m'   # steel blue — quota labels

SEP=$(printf "${DIM}${STEEL} │ ${RESET}")   # thin vertical bar separator

# ── Git branch ───────────────────────────────────────────────────────────────
git_branch=""
if [ -n "$cwd" ] && git -C "$cwd" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git_branch=$(git -C "$cwd" symbolic-ref --short HEAD 2>/dev/null \
    || git -C "$cwd" rev-parse --short HEAD 2>/dev/null)
fi

# ── Current in-progress task ─────────────────────────────────────────────────
current_task=""
# Task tools write tasks/<list>/<id>.json; interactive lists are session-<sid8>, -p uses the full sid
tasks_root="$HOME/.claude/tasks"
if [ -n "$session_id" ]; then
  for tasks_dir in "$tasks_root/session-${session_id:0:8}" "$tasks_root/${session_id}"; do
    [ -d "$tasks_dir" ] || continue
    current_task=$(cat "$tasks_dir"/*.json 2>/dev/null \
      | jq -rs '[.[] | select(.status == "in_progress")] | first | (.activeForm // .subject) // empty' 2>/dev/null)
    [ -n "$current_task" ] && break
  done
  if [ ${#current_task} -gt 45 ]; then
    current_task="${current_task:0:45}…"
  fi
fi

# ── Context usage ─────────────────────────────────────────────────────────────
ctx_str=""
if [ -n "$used_pct" ]; then
  pct_int=$(printf "%.0f" "$used_pct" 2>/dev/null || echo "$used_pct" | cut -d. -f1)
  if   [ "$pct_int" -le 50 ] 2>/dev/null; then ctx_color="$CTX_GREEN"
  elif [ "$pct_int" -le 75 ] 2>/dev/null; then ctx_color="$CTX_YELLOW"
  else                                          ctx_color="$CTX_RED"
  fi
  # Mini bar: filled ● and empty ○ blocks
  filled=$(( pct_int / 20 ))   # 0-5 filled blocks
  bar=""
  for i in 1 2 3 4 5; do
    if [ "$i" -le "$filled" ]; then bar="${bar}●"; else bar="${bar}○"; fi
  done
  ctx_str=$(printf "${ctx_color}${bar} %s%%${RESET}" "$pct_int")
fi

# ── Account quota (rate limits) ───────────────────────────────────────────────
# Helper: pick color based on used percentage (green→yellow→red)
quota_color() {
  local pct="$1"
  local pct_int
  pct_int=$(printf "%.0f" "$pct" 2>/dev/null || echo "$pct" | cut -d. -f1)
  if   [ "$pct_int" -le 50 ] 2>/dev/null; then printf '%s' "$CTX_GREEN"
  elif [ "$pct_int" -le 80 ] 2>/dev/null; then printf '%s' "$CTX_YELLOW"
  else                                         printf '%s' "$CTX_RED"
  fi
}

quota_str=""
if [ -n "$rate_5h" ] || [ -n "$rate_7d" ]; then
  quota_parts=""
  if [ -n "$rate_5h" ]; then
    pct_5h_int=$(printf "%.0f" "$rate_5h" 2>/dev/null || echo "$rate_5h" | cut -d. -f1)
    col=$(quota_color "$rate_5h")
    # Append reset time if available
    reset_str=""
    if [ -n "$rate_5h_reset" ] && [ "$rate_5h_reset" != "null" ]; then
      # Handle both ISO 8601 strings and numeric epoch timestamps
      ts="$rate_5h_reset"
      if [ "$ts" -eq "$ts" ] 2>/dev/null; then
        # Numeric: epoch timestamp — normalize ms to seconds if needed
        if [ "$ts" -gt 9999999999 ] 2>/dev/null; then
          ts=$(( ts / 1000 ))
        fi
        reset_time=$(date -d "@${ts}" "+%H:%M" 2>/dev/null)
      else
        # String: ISO 8601 — pass directly (no @ prefix)
        reset_time=$(date -d "${ts}" "+%H:%M" 2>/dev/null)
      fi
      [ -n "$reset_time" ] && reset_str=$(printf " ${DIM}⏱ %s${RESET}" "$reset_time")
    fi
    quota_parts=$(printf "${QUOTA_LABEL}5h:${col}%s%%${RESET}%s" "$pct_5h_int" "$reset_str")
  fi
  if [ -n "$rate_7d" ]; then
    pct_7d_int=$(printf "%.0f" "$rate_7d" 2>/dev/null || echo "$rate_7d" | cut -d. -f1)
    col=$(quota_color "$rate_7d")
    part=$(printf "${QUOTA_LABEL}7d:${col}%s%%${RESET}" "$pct_7d_int")
    if [ -n "$quota_parts" ]; then
      quota_parts="${quota_parts} ${part}"
    else
      quota_parts="$part"
    fi
  fi
  quota_str="$quota_parts"
fi

# ── Assemble segments ─────────────────────────────────────────────────────────
segments=()

# Git branch
if [ -n "$git_branch" ]; then
  segments+=( "$(printf "${MINT}${BOLD} %s${RESET}" "$git_branch")" )
fi

# Model
if [ -n "$model" ]; then
  segments+=( "$(printf "${LAVENDER}⬡ %s${RESET}" "$model")" )
fi

# Current task
if [ -n "$current_task" ]; then
  segments+=( "$(printf "${PEACH}» %s${RESET}" "$current_task")" )
fi

# Context bar
if [ -n "$ctx_str" ]; then
  segments+=( "$ctx_str" )
fi

# Account quota (rate limits)
if [ -n "$quota_str" ]; then
  segments+=( "$quota_str" )
fi

# ── Join with separator ───────────────────────────────────────────────────────
line=""
for seg in "${segments[@]}"; do
  if [ -z "$line" ]; then
    line="$seg"
  else
    line="${line}${SEP}${seg}"
  fi
done

printf '%s' "$line"

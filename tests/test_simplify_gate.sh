#!/usr/bin/env bash
# Behavior test for the simplify-gate and memory-reminder hooks, run against a throwaway repo.
# HOOKS_DIR=<dir> tests another copy of the scripts.
set -u
HOOKS_DIR="${HOOKS_DIR:-$(cd "$(dirname "$0")/../hooks" && pwd)}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export TEMP="$work/state" TMPDIR="$work/state" HOME="$work/home"
unset CLAUDE_WORKING_DIRECTORY
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
mkdir -p "$TEMP" "$HOME" "$work/repo" "$work/plain"
fails=0

check() { # name, expected substring ('' = no output), actual
  if { [ -z "$2" ] && [ -z "$3" ]; } || { [ -n "$2" ] && [[ "$3" == *"$2"* ]]; }; then echo "ok   $1"
  else echo "FAIL $1: wanted '$2', got '$3'"; fails=$((fails + 1)); fi
}
hook() { printf '%s' "${2:-{\}}" | bash "$HOOKS_DIR/$1" 2>&1; }
prompt() { hook simplify-rearm.sh "{\"session_id\":\"s\",\"prompt\":\"$1\"}"; }
lines() { seq "$1" "$2"; }

cd "$work/plain" || exit 1
check "outside git: prompt is silent" "" "$(prompt hi)"
check "outside git: stop is silent" "{}" "$(hook simplify-gate.sh)"

cd "$work/repo" && git init -q . && git config core.autocrlf false
check "no commits: prompt is silent" "" "$(prompt hi)"
check "no commits: stop is silent" "{}" "$(hook simplify-gate.sh)"

lines 1 10 > a.txt && git add a.txt && git commit -qm one
lines 1 40 > a.txt # 30 lines that exist before the session starts
hook simplify-gate-reset.sh
check "work from before the session does not count" "{}" "$(hook simplify-gate.sh)"

lines 1 59 > a.txt
check "19 new lines: silent" "" "$(prompt hi)"
lines 1 60 > a.txt
check "20 new lines: prompt reminder" "[simplify-gate] 20 unreviewed lines" "$(prompt hi)"
check "20 new lines: stop reminder" "Reminder: 20 unreviewed lines" "$(hook simplify-gate.sh)"
check "reminder is valid JSON" "UserPromptSubmit" "$(prompt hi | "$(command -v python3 || command -v python)" -c 'import json,sys; print(json.load(sys.stdin)["hookSpecificOutput"]["hookEventName"])')"

git commit -qam two
check "committed work still counts" "Reminder: 20 unreviewed lines" "$(hook simplify-gate.sh)"
lines 11 60 > a.txt
check "committed and uncommitted add up" "Reminder: 30 unreviewed lines" "$(hook simplify-gate.sh)"
printf '\0\1\2' > b.bin && git add b.bin
check "binary files count as 0" "Reminder: 30 unreviewed lines" "$(hook simplify-gate.sh)"

for p in "/reviewer" "/simplify-skip" "please /review" 'x \"prompt\":\"/review\"'; do
  check "not a review command: $p" "unreviewed lines" "$(prompt "$p")"
done
for p in "/review" "/code-review main" "/code-review:code-review" '/simplify\nthis'; do
  rm -f "$TEMP"/claude-acked-*
  check "review command: $p" "" "$(prompt "$p")"
  check "  stop after it is silent" "{}" "$(hook simplify-gate.sh)"
  check "  and the work stays acknowledged" "" "$(prompt hi)"
done

remind() { hook memory-reminder.sh "{\"session_id\":\"s\",\"cwd\":\"$1\",\"prompt\":\"hi\"}"; }
check "memory: first prompt reminds" "Periodic memory check" "$(remind 'C:\\code\\my repo')"
check "memory: second prompt is silent" "" "$(remind 'C:\\code\\my repo')"
check "memory: another folder reminds" "Periodic memory check" "$(remind '/code/other')"
check "memory: stamp name" "C--code-my-repo" "$(ls "$HOME/.claude/hooks/.memory-reminder")"
echo 1 > "$HOME/.claude/hooks/.memory-reminder/C--code-my-repo"
check "memory: reminds again after the interval" "Periodic memory check" "$(remind 'C:\\code\\my repo')"

# Claude Code is a native program on Windows, and its pipe behaves differently from a shell pipe.
native() {
  "$(command -v python3 || command -v python)" - "$BASH" "$HOOKS_DIR/$1" "$2" <<'PY'
import subprocess, sys
r = subprocess.run([sys.argv[1], sys.argv[2]], input=sys.argv[3].encode(), capture_output=True)
sys.stdout.write((r.stdout + r.stderr).decode())
PY
}
rm -f "$TEMP"/claude-acked-*
check "native pipe: prompt reminder" '{"hookSpecificOutput"' "$(native simplify-rearm.sh '{"prompt":"hi"}')"
check "native pipe: review command" "" "$(native simplify-rearm.sh '{"prompt":"/review"}')"
check "native pipe: stop" "{}" "$(native simplify-gate.sh '{}')"
check "native pipe: memory" '{"hookSpecificOutput"' "$(native memory-reminder.sh '{"cwd":"/native"}')"
check "native pipe: memory used the folder" "-native" "$(ls "$HOME/.claude/hooks/.memory-reminder")"

[ "$fails" -eq 0 ] && echo "all ok" || { echo "$fails failed"; exit 1; }

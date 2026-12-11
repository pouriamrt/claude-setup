#!/usr/bin/env bash
# Fail if any scanned text holds personal paths, emails, tokens, or local denylist strings.
# Usage: leak-scan.sh [--staged | -  | FILE...]   (no args: all tracked files)
#   --staged  scan files staged for commit      -  scan stdin
# A local denylist (one fixed string per line, # comments) is read from
# $LEAK_DENYLIST, default ~/.claude/leak-denylist.txt. It is never committed.
set -u

# Generic patterns: safe to publish, used in CI too.
patterns=(
  '[A-Za-z]:[\\/]+Users[\\/]+[A-Za-z0-9._-]+'   # C:/Users/name, C:\Users\name
  '/[a-z]/Users/[A-Za-z0-9._-]+'                # /c/Users/name (Git Bash)
  '/home/[a-z][a-z0-9._-]+/'                    # /home/name/
  '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'  # email
  'gh[pousr]_[A-Za-z0-9]{36,}'                  # GitHub tokens
  'github_pat_[A-Za-z0-9_]{20,}'
  'sk-ant-[A-Za-z0-9_-]{16,}'                   # Anthropic
  'sk-[A-Za-z0-9]{32,}'                         # OpenAI-style
  'AKIA[0-9A-Z]{16}'                            # AWS access key
  'hf_[A-Za-z0-9]{30,}'                         # Hugging Face
  'xox[baprs]-[A-Za-z0-9-]{10,}'                # Slack
  '-----BEGIN [A-Z ]*PRIVATE KEY-----'
)
# Matches that are fine to publish.
allow='git@github\.com|noreply@|@users\.noreply\.github\.com|[A-Za-z]:[\\/]+Users[\\/]+(<|\$|%|Public)|/home/runner/'

deny="${LEAK_DENYLIST:-$HOME/.claude/leak-denylist.txt}"
self="scripts/leak-scan.sh"

collect() {
  case "${1:-}" in
    --staged) git diff --cached --name-only --diff-filter=ACMR ;;
    "") git ls-files ;;
    *) printf '%s\n' "$@" ;;
  esac
}

scan_stream() { # scan_stream <label>  (reads stdin)
  local label=$1 text hits=0
  text=$(cat)
  for p in "${patterns[@]}"; do
    out=$(printf '%s\n' "$text" | grep -nEe "$p" | grep -vEe "$allow")
    [ -n "$out" ] && { printf '%s\n' "$out" | sed "s#^#$label:#"; hits=1; }
  done
  if [ -f "$deny" ]; then
    out=$(printf '%s\n' "$text" | grep -nFif <(grep -vE '^\s*(#|$)' "$deny" | tr -d '\r'))
    [ -n "$out" ] && { printf '%s\n' "$out" | sed "s#^#$label:#"; hits=1; }
  fi
  return $hits
}

status=0
if [ "${1:-}" = "-" ]; then
  scan_stream stdin || status=1
else
  while IFS= read -r f; do
    [ "$f" = "$self" ] && continue   # pattern list would match itself
    if [ "${1:-}" = "--staged" ]; then  # what gets committed is the index blob, not the file on disk
      git show ":$f" 2>/dev/null | scan_stream "$f" || status=1
    else
      [ -f "$f" ] || continue
      scan_stream "$f" < "$f" || status=1
    fi
  done < <(collect "$@")
fi
[ $status -ne 0 ] && echo "leak-scan: personal or secret content found (see above)" >&2
exit $status

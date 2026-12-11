#!/usr/bin/env bash
# Leak scanner must flag personal/secret patterns and pass neutral text.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
scan="$here/scripts/leak-scan.sh"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0
deny="$tmp/deny.txt"; printf "%s\n" "# comment" "zebra""fish" > "$deny"

expect() { # expect <exit> <label> <content>
  printf '%s\n' "$3" > "$tmp/f.txt"
  LEAK_DENYLIST="$deny" bash "$scan" "$tmp/f.txt" >/dev/null 2>&1; got=$?
  if [ "$got" -ne "$1" ]; then echo "FAIL [$2]: want $1 got $got"; fail=1; else echo "ok   [$2]"; fi
}

expect 1 win-path   "see C:/Us""ers/alice/x"
expect 1 win-bslash "see C:\\Us""ers\\alice\\x"
expect 1 msys-path  "cd /c/Us""ers/alice"
expect 1 email      "mail a.b@""example.com now"
expect 1 gh-token   "ghp_$(printf 'a%.0s' {1..36})"
expect 1 anthropic  "key sk-""ant-abcdefghijklmnopqrst"
expect 1 aws        "AK""IAABCDEFGHIJKLMNOP"
expect 1 denylist   "I like Zebra""Fish a lot"
expect 0 tilde      'bash ~/.claude/hooks/shared/x.sh'
expect 0 placeholder 'C:/Users/<you>/.claude and $HOME'
expect 0 gh-noreply  "123456+someone@users.noreply.github.com"

# --staged must scan the staged blob, not the working-tree file.
g="$tmp/repo"; mkdir -p "$g" && git -C "$g" init -q
printf 'see C:/Us''ers/alice/x\n' > "$g/f.txt"; git -C "$g" add f.txt
printf 'clean\n' > "$g/f.txt"
(cd "$g" && LEAK_DENYLIST="$deny" bash "$scan" --staged >/dev/null 2>&1); got=$?
if [ "$got" -ne 1 ]; then echo "FAIL [staged-blob]: want 1 got $got"; fail=1; else echo "ok   [staged-blob]"; fi
exit $fail

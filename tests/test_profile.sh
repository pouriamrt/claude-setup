#!/usr/bin/env bash
# Profile test: throwaway HOME (with a space), stand-ins for every network tool, a copy of the repo with its own lists.
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
fail=0
ok()   { echo "ok   [$1]"; }
bad()  { echo "FAIL [$1]"; fail=1; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
wp() { cygpath -w "$1" 2>/dev/null || printf '%s' "$1"; }

T=$(mktemp -d "${TMPDIR:-/tmp}/p rofile.XXXX")
cleanup() { find "$T" -type l -exec rm {} + 2>/dev/null; rm -rf "$T"; }  # unlink junctions first, never follow them
trap cleanup EXIT

# The copy lets tests edit the lists.
R="$T/repo"; mkdir -p "$R"
(cd "$REPO" && git ls-files -co --exclude-standard -z | xargs -0 tar -cf -) | (cd "$R" && tar -xf -)
P="$R/profiles/ai-pc"
reset_lists() { # small made-up lists, so tests do not depend on the real ones
  local f; for f in skills clone ecc tools plugins mcp own; do echo none > "$P/$f.txt"; done
  printf 'skill explain-work\ncommand gloop\n' > "$P/own.txt"
}
reset_lists

FAKE="$T/fakebin"; mkdir -p "$FAKE"
for t in npx git claude; do
  printf '#!/usr/bin/env bash\necho "%s $*" >> "%s/seen.txt"\n' "$t" "$T" > "$FAKE/$t"; chmod +x "$FAKE/$t"
done

new_home() { H=$(mktemp -d "$T/h ome.XXXX"); C="$H/.claude"; : > "$T/seen.txt"; }
run() { PATH="$FAKE:$PATH" HOME="$H" USERPROFILE="$(wp "$H")" bash "$R/install.sh" "$@" > "$T/run.log" 2>&1; }
links() { find "$C/skills" -mindepth 1 -maxdepth 1 -type l 2>/dev/null | sed 's|.*/||' | sort | tr '\n' ' '; }

# --- choosing a profile
new_home
run --profile nope --offline; rc=$?
check unknown-profile-64      "[ $rc -eq 64 ] && grep -q ai-pc '$T/run.log'"
check unknown-profile-clean   "[ ! -e \"$C\" ]"
run --profile; rc=$?
check missing-profile-name-64 "[ $rc -eq 64 ]"

run --profile ai-pc --offline --dry-run
check dry-run-not-saved       "[ ! -e \"$C/.claude-setup-profile\" ]"

run --profile ai-pc --offline || bad "profile run exit"
check profile-saved           "[ \"\$(cat \"$C/.claude-setup-profile\")\" = ai-pc ]"
check only-listed-skills      "[ \"\$(links)\" = 'explain-work ' ]"
check only-listed-commands    "[ \"\$(ls \"$C/commands\")\" = gloop.md ]"

rm -rf "$C/commands"
run --offline || bad "second run exit"
check profile-remembered      "[ \"\$(ls \"$C/commands\")\" = gloop.md ]"

printf 'skill no-such-skill\n' >> "$P/own.txt"
run --offline; rc=$?
check unknown-own-skill-fails "[ $rc -eq 1 ] && grep -q no-such-skill '$T/run.log' && [ ! -L \"$C/skills/no-such-skill\" ]"
reset_lists

# --- private lists in ~/.claude/claude-setup.local
new_home; mkdir -p "$C/claude-setup.local"
printf 'someone/private-repo private-skill\r\n' > "$C/claude-setup.local/skills.txt"
run
check local-list-needs-profile "! grep -q private-skill '$T/seen.txt'"
run --profile=ai-pc
check local-list-read          "grep -q 'skills add someone/private-repo -s private-skill -g' '$T/seen.txt'"

# --- no profile: as before, minus video-analyzer
new_home; run --offline
check no-profile-skills  "[ \"\$(links)\" = 'c4-architecture-deck downloading-meeting-transcripts explain-work repomix team-driven-development ' ]"
check no-profile-file    "[ ! -e \"$C/.claude-setup-profile\" ]"
run --profile ai-pc --offline; printf 'skill video-analyzer\n' >> "$P/own.txt"; run --offline
check profile-links-video "links | grep -q video-analyzer"
rm "$C/.claude-setup-profile"; run --offline
check existing-link-stays "links | grep -q video-analyzer"
reset_lists

exit $fail

#!/usr/bin/env bash
# Installer test: fresh HOME (with a space), offline mode, run twice, pre-seeded user files.
set -u
unset TMPDIR  # Git Bash can spell /tmp two ways, and install.sh compares paths
REPO=$(cd "$(dirname "$0")/.." && pwd)
fail=0
ok()   { echo "ok   [$1]"; }
bad()  { echo "FAIL [$1]"; fail=1; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

real() { (cd "$1" 2>/dev/null && pwd -P); }
wp() { cygpath -w "$1" 2>/dev/null || printf '%s' "$1"; }
is_link_into_repo() { [ -L "$1" ] && [ "$(real "$1")" = "$(real "$REPO/$2")" ]; }

H=$(mktemp -d "${TMPDIR:-/tmp}/h ome.XXXX")
cleanup() { find "$H" -type l -exec rm {} + 2>/dev/null; rm -rf "$H"; }  # unlink junctions first, never follow them
trap cleanup EXIT
C="$H/.claude"

# Pre-seed: user-written CLAUDE.md, a real rules/common dir, a settings file with a personal hook.
mkdir -p "$C/rules/common"
echo "my own notes" > "$C/CLAUDE.md"
echo "old rule" > "$C/rules/common/old.md"
cat > "$C/settings.json" <<'EOF'
{"model": "opus", "hooks": {"Stop": [{"hooks": [{"type": "command", "command": "bash ~/.claude/hooks/mine.sh"}]}]}}
EOF

HOME="$H" USERPROFILE="$(wp "$H")" bash "$REPO/install.sh" --offline > "$H/run1.log" 2>&1 || { bad "run1 exit"; tail -20 "$H/run1.log"; }

check stub-imports-repo   "grep -qF \"@\$(cd \"$REPO\" && pwd -W 2>/dev/null || pwd)/CLAUDE.md\" \"$C/CLAUDE.md\""
check personal-file       "[ -f \"$C/CLAUDE.personal.md\" ]"
check user-claude-backed  "grep -rqx 'my own notes' \"$C/backups\""
check rules-common-link   "is_link_into_repo \"$C/rules/common\" rules/common"
check rules-python-link   "is_link_into_repo \"$C/rules/python\" rules/python"
check old-rule-backed     "find \"$C/backups\" -name old.md | grep -q ."
check hooks-shared-link   "is_link_into_repo \"$C/hooks/shared\" hooks"
check own-skill-link      "is_link_into_repo \"$C/skills/explain-work\" skills/explain-work"
check gloop-copied        "cmp -s \"$REPO/commands/gloop.md\" \"$C/commands/gloop.md\""
check gloop-owned         "grep -qx 'commands/gloop.md' \"$C/.claude-setup-owned\""
check statusline-copied   "[ -f \"$C/statusline-command.sh\" ]"
check settings-statusline "grep -q statusline-command \"$C/settings.json\""
check settings-model-kept "grep -q '\"model\": \"opus\"' \"$C/settings.json\""
check personal-hook-kept  "grep -q 'hooks/mine.sh' \"$C/settings.json\""

backups1=$(find "$C/backups" -type f | wc -l)
hooks1=$(grep -o '"command"' "$C/settings.json" | wc -l)
HOME="$H" USERPROFILE="$(wp "$H")" bash "$REPO/install.sh" --offline > "$H/run2.log" 2>&1 || bad "run2 exit"
check idempotent-backups  "[ \$(find \"$C/backups\" -type f | wc -l) -eq $backups1 ]"
check idempotent-hooks    "[ \$(grep -o '\"command\"' \"$C/settings.json\" | wc -l) -eq $hooks1 ]"
check no-nested-junction  "[ ! -e \"$REPO/rules/common/common\" ] && [ ! -e \"$REPO/hooks/hooks\" ]"
check settings-bak-once   "[ \$(ls \"$C\" | grep -c '^settings.json.bak-') -le 1 ]"

HOME="$H" USERPROFILE="$(wp "$H")" bash "$REPO/install.sh" --check > "$H/check.log" 2>&1
check check-clean         "! grep -q DRIFT \"$H/check.log\""
echo changed >> "$C/commands/gloop.md"
HOME="$H" USERPROFILE="$(wp "$H")" bash "$REPO/install.sh" --check > "$H/check.log" 2>&1
check check-drift         "grep -q 'DRIFT.*gloop.md' \"$H/check.log\""

# Network tools must see the temp home too: Node on Windows reads USERPROFILE, not HOME.
FAKE="$H/fakebin"; mkdir -p "$FAKE"
for t in npx git officecli playwright-cli; do
  printf '#!/usr/bin/env bash\necho "%s ${USERPROFILE:-$HOME} $*" >> "%s/seen.txt"\nexit 1\n' "$t" "$H" > "$FAKE/$t"; chmod +x "$FAKE/$t"
done
want=$( (cygpath -w "$H" 2>/dev/null || echo "$H") )
mkdir -p "$C/skills/ms-teams-cli"
PATH="$FAKE:$PATH" HOME="$H" USERPROFILE="$(wp "$H")" bash "$REPO/install.sh" > "$H/run3.log" 2>&1
check tools-saw-npx       "grep -q '^npx ' \"$H/seen.txt\""
check tools-see-temp-home "! grep -v -F \"$want\" \"$H/seen.txt\" | grep -q ."
check skip-aliased-skill  "! grep -q 'skills add pouriamrt/ms-teams-cli' \"$H/seen.txt\""

# I2: a stub the user added lines to is backed up before being rewritten.
echo "remember: prefer tabs" >> "$C/CLAUDE.md"
HOME="$H" USERPROFILE="$(wp "$H")" bash "$REPO/install.sh" --offline > "$H/run4.log" 2>&1
check edited-stub-backed  "grep -rqx 'remember: prefer tabs' \"$C/backups\""

# I3: a drifted installer-owned command is backed up before being overwritten.
echo "my tweak" >> "$C/commands/gloop.md"
HOME="$H" USERPROFILE="$(wp "$H")" bash "$REPO/install.sh" --offline > "$H/run5.log" 2>&1
check drifted-copy-backed "grep -rqx 'my tweak' \"$C/backups\""

# I5: invalid settings.json -> non-zero exit, file untouched.
echo '{broken' > "$C/settings.json"
HOME="$H" USERPROFILE="$(wp "$H")" bash "$REPO/install.sh" --offline > "$H/run6.log" 2>&1; rc=$?
check fail-exit-nonzero   "[ $rc -ne 0 ]"
check broken-untouched    "[ \"\$(cat \"$C/settings.json\")\" = '{broken' ]"

# I1: repo path with a space -> stub uses ~/ form with escaped spaces.
H2=$(mktemp -d "${TMPDIR:-/tmp}/h2.XXXX"); R2="$H2/my repo/claude-setup"; mkdir -p "$R2"
(cd "$REPO" && git ls-files -co --exclude-standard -z | xargs -0 tar -cf -) | (cd "$R2" && tar -xf -)
git -C "$R2" init -q; HOME="$H2" USERPROFILE="$(wp "$H2")" bash "$R2/install.sh" --offline > "$H2/run.log" 2>&1
check space-stub-tilde    "grep -qx '@~/my\\\\ repo/claude-setup/CLAUDE.md' \"$H2/.claude/CLAUDE.md\""
check clone-hooks-path   "[ \"\$(git -C \"$R2\" config core.hooksPath)\" = .githooks ]"
find "$H2" -type l -exec rm {} + 2>/dev/null; rm -rf "$H2"

# HOME and USERPROFILE pointing at different folders: refuse before touching anything.
H3=$(mktemp -d "${TMPDIR:-/tmp}/h3.XXXX"); O3=$(mktemp -d "${TMPDIR:-/tmp}/o3.XXXX")
if uname -s | grep -qiE 'mingw|msys|cygwin'; then   # USERPROFILE means nothing elsewhere
  HOME="$H3" USERPROFILE="$(wp "$O3")" bash "$REPO/install.sh" --offline > "$H3/run.log" 2>&1; rc=$?
  check home-mismatch-stops "[ $rc -ne 0 ] && [ ! -e \"$H3/.claude\" ]"
fi
HOME="$H3" USERPROFILE="$(wp "$H3")" CLAUDE_CONFIG_DIR="$O3" bash "$REPO/install.sh" --offline > "$H3/run2.log" 2>&1; rc=$?
check config-dir-stops    "[ $rc -ne 0 ] && [ ! -e \"$H3/.claude\" ]"
rm -rf "$H3" "$O3"

exit $fail

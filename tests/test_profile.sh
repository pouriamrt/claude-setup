#!/usr/bin/env bash
# Profile test: throwaway HOME (with a space), stand-ins for every network tool, a copy of the repo with its own lists.
set -u
unset TMPDIR  # Git Bash can spell /tmp two ways, and install.sh compares paths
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

# --- the real ai-pc lists, before the tests replace them
names() { cat "$P"/{plugins,skills,clone,ecc,own,tools,mcp}.txt | tr -d '\r' | grep -vE '^(#|$)'; }
for n in superpowers ponytail context7 pyright-lsp typescript-lsp frontend-design watch codex claude-md-management last30days \
  visual-explainer langchain-skills humanizer structural-humanizer spec-review grilling explain-work outlook-cli teams-cli officecli \
  downloading-meeting-transcripts agent-reach playwright-cli impeccable design-taste-frontend archify llama-cpp gguf-quantization \
  hf-cli rocm-doctor apu-memory-tuner supabase-postgres-best-practices property-based-testing video-analyzer code-reviewer \
  python-reviewer security-reviewer python-testing backend-patterns team-driven-development gloop verify codegraph chrome-devtools; do
  names | grep -qE "(^|[ /])$n([ @.|]|\$)" || bad "ai-pc lists $n"
done
check left-out-on-purpose "! names | grep -E 'caveman|adhd'"
check built-in-code-review-visible "! cat '$P'/*.txt '$R'/manifest/*.txt | grep -E '(^|[ /])code-review([ .]|\$)' && [ ! -e '$R/skills/code-review' ]"
# What the shared instructions tell Claude to use must be installed, or the profile must name a replacement.
for n in $(cat "$R"/manifest/{skills,ecc}.txt | tr -d '\r' | grep -vE '^(#|$)' | sed -E 's|^[^ ]+/[^ ]+ ([^ ]+).*|\1|; s|.*/||; s|\.md$||') team-driven-development spec-review python-testing backend-patterns gloop verify; do
  grep -qE "\`/?$n\`|\*\*$n\*\*" "$R/CLAUDE.md" "$R"/rules/*/*.md || continue
  names | grep -qE "(^|[ /])$n([ @.|]|\$)" || grep -q "\`$n\`" "$P/CLAUDE.md" || bad "instructions mention $n, ai-pc does not install it"
done
for n in ripgrep tree ast-grep; do cut -f2 "$P/apps.tsv" | grep -qx "$n" || bad "rules/common/tools.md uses $n, bootstrap.sh does not install it"; done
reset_lists

# Stand-ins log each call to seen.txt and fail when it contains the text in $T/fail.
export T; FAKE="$T/fakebin"; mkdir -p "$FAKE"
fake() { # fake <name>: body on stdin
  { echo '#!/usr/bin/env bash'
    echo 'all="$(basename "$0") $*"; echo "$all" >> "$T/seen.txt"'
    echo '[ -s "$T/fail" ] && [[ $all == *"$(cat "$T/fail")"* ]] && exit 1'
    cat; } > "$FAKE/$1"; chmod +x "$FAKE/$1"
}
fake npx <<'EOS'
case "$*" in
  *"skills add"*)    mkdir -p "$HOME/.claude/skills/$6/.claude-plugin" ;;
  *"skills remove"*) rm -rf "$HOME/.claude/skills/$4" ;;
esac
EOS
fake git <<'EOS'
[ "$1" = clone ] || exit 0
d=${!#}; mkdir -p "$d/.git" "$d/agents" "$d/skills/one" "$d/skills/folder"
echo "an agent" > "$d/agents/a.md"; echo x > "$d/skills/one/SKILL.md"; echo x > "$d/skills/folder/SKILL.md"
EOS
fake tool-cli <<'EOS'
mkdir -p "$HOME/.agents/skills/tool" "$HOME/.claude/skills"; echo x > "$HOME/.agents/skills/tool/SKILL.md"
ln -sfn "$HOME/.agents/skills/tool" "$HOME/.claude/skills/tool"
EOS
fake claude <<'EOS'
P="$HOME/fake-plugins" M="$HOME/fake-mcp"; touch "$P" "$M"
case "$1 $2" in
  "plugin list") awk 'BEGIN{printf "["} {printf "%s{\"id\":\"%s\",\"scope\":\"%s\",\"enabled\":true}",(NR>1?",":""),$1,$2} END{print "]"}' "$P" ;;
  "plugin marketplace") [ "$3" = list ] && echo '[{"name":"known"}]' ;;
  "plugin install") echo "$3 user" >> "$P" ;;
  "plugin uninstall") grep -q "^$3 " "$P" || exit 1; grep -v "^$3 " "$P" > "$P.new"; mv "$P.new" "$P" ;;
  "mcp add") echo "$5" >> "$M" ;;
  "mcp get") grep -qx "$3" "$M"; exit ;;
  "mcp remove") grep -qx "$5" "$M" || exit 1; grep -vx "$5" "$M" > "$M.new"; mv "$M.new" "$M" ;;
esac; exit 0
EOS

new_home() { H=$(mktemp -d "$T/h ome.XXXX"); C="$H/.claude"; : > "$T/seen.txt"; : > "$T/fail"; }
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
check denylist-warning "grep -q 'leak-denylist.txt is missing: private names will not be blocked in commits' '$T/run.log'"
check login-list       "tail -12 '$T/run.log' | grep -q 'gh auth login'"
check profile-saved           "[ \"\$(cat \"$C/.claude-setup-profile\")\" = ai-pc ]"
check only-listed-skills      "[ \"\$(links)\" = 'explain-work ' ]"
check only-listed-commands    "[ \"\$(ls \"$C/commands\")\" = gloop.md ]"

touch "$C/leak-denylist.txt"
rm -rf "$C/commands"
run --offline || bad "second run exit"
check denylist-no-warning "! grep -q leak-denylist '$T/run.log'"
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
check no-profile-skills  "[ \"\$(links)\" = 'backend-patterns downloading-meeting-transcripts explain-work python-testing spec-review team-driven-development ' ]"
check no-profile-no-extras "! grep -qE 'leak-denylist|auth login' '$T/run.log'"
check no-profile-file    "[ ! -e \"$C/.claude-setup-profile\" ]"
run --profile ai-pc --offline; printf 'skill video-analyzer\n' >> "$P/own.txt"; run --offline
check profile-links-video "links | grep -q video-analyzer"
rm "$C/.claude-setup-profile"; run --offline
check existing-link-stays "links | grep -q video-analyzer"
reset_lists

# --- install, record, remove
S() { cat "$C/.claude-setup-state" 2>/dev/null; }
seen() { grep -c -- "$1" "$T/seen.txt"; }
full_lists() {
  reset_lists
  printf 'good@market owner/market\nquiet@known owner/known off\nmine@known owner/known\n' > "$P/plugins.txt"
  echo 'graph graph-bin serve --mcp' > "$P/mcp.txt"
  echo 'owner/repo writer' > "$P/skills.txt"
  echo 'owner/clone cloned skills/one' > "$P/clone.txt"
  printf 'agents/a.md\nskills/folder\n' > "$P/ecc.txt"
  echo 'tool-cli|see docs|tool-cli skills' > "$P/tools.txt"
}
full_lists; new_home; echo "mine@known user" > "$H/fake-plugins"
run --profile ai-pc || { bad "full run exit"; tail -20 "$T/run.log"; }
check marketplace-added    "[ $(seen 'plugin marketplace add owner/market') -eq 1 ] && [ $(seen 'marketplace add owner/known') -eq 0 ]"
check plugin-installed     "[ $(seen 'plugin install good@market -s user') -eq 1 ]"
check off-plugin-disabled  "[ $(seen 'plugin disable') -eq 1 ] && [ $(seen 'plugin disable quiet@known -s user') -eq 1 ]"
check mcp-added            "[ $(seen 'mcp add -s user graph -- graph-bin serve --mcp') -eq 1 ]"
check every-kind-recorded  "[ \"\$(S | cut -f1 | sort -u | tr '\n' ' ')\" = 'clone command ecc mcp own plugin skill toolskill ' ]"
check no-plugin-manifest   "[ -d \"$C/skills/writer\" ] && [ ! -e \"$C/skills/writer/.claude-plugin\" ]"
check own-item-unrecorded  "! S | grep -q mine@known"

state1=$(S); : > "$T/seen.txt"
run || bad "repeat run exit"
check repeat-installs-nothing "! grep -E 'install|skills add|clone|mcp add|tool-cli|disable' '$T/seen.txt'"
check repeat-keeps-state      "[ \"\$(S)\" = \"$state1\" ]"

run --update || bad "update run exit"
check update-moves-plugins "[ $(seen 'plugin marketplace update') -eq 1 ] && [ $(seen 'plugin update good@market -s user') -eq 1 ] && [ $(seen 'plugin install') -eq 0 ]"
check update-keeps-state   "[ \"\$(S | sort)\" = \"$(sort <<< "$state1")\" ]"

run --check
check check-ok             "grep -q 'ok  *plugin good@market' '$T/run.log' && grep -q 'ok  *skill writer' '$T/run.log'"
echo "extra@known user" >> "$H/fake-plugins"; echo "office@synced synced" >> "$H/fake-plugins"; rm -rf "$C/skills/writer"
run --check
check check-missing        "grep -q 'MISSING  *skill writer' '$T/run.log'"
check check-extra          "grep -q 'not on the list  *plugin extra@known' '$T/run.log'"
check check-synced         "sed -n '/from your claude.ai account/,\$p' '$T/run.log' | grep -q office@synced && ! grep -q 'not on the list.*office' '$T/run.log'"

run; echo "my edit" >> "$C/agents/a.md"; echo "my skill edit" > "$C/skills/writer/SKILL.md"
reset_lists; echo none > "$P/own.txt"; : > "$T/seen.txt"; before=$(S)
run --dry-run
check dry-run-shows-removal   "grep -q 'would remove plugin good@market' '$T/run.log' && grep -q 'would remove ecc agents/a.md' '$T/run.log'"
check dry-run-removes-nothing "! grep -E 'uninstall|remove' '$T/seen.txt' && [ \"\$(S)\" = \"$before\" ]"
run --offline
check offline-no-network-removal "! grep -E 'uninstall|remove' '$T/seen.txt' && S | grep -q good@market"
run || { bad "removal run exit"; tail "$T/run.log"; }
check plugin-removed     "[ $(seen 'plugin uninstall good@market -s user') -eq 1 ]"
check mcp-removed        "[ $(seen 'mcp remove -s user graph') -eq 1 ]"
check skill-removed      "[ $(seen 'skills remove writer -g -a claude-code -y') -eq 1 ]"
check files-removed      "[ -z \"\$(ls \"$C/skills\" \"$C/commands\" \"$C/agents\" | grep -v :)\" ]"
check tool-skill-can-return "[ ! -e \"$H/.agents/skills/tool\" ]"
check link-targets-kept  "[ -f '$R/skills/explain-work/SKILL.md' ] && [ -f \"$H/.agents/skills/cloned/skills/one/SKILL.md\" ]"
check edited-agent-kept  "grep -rqx 'my edit' \"$C/backups\""
check edited-skill-kept  "grep -rqx 'my skill edit' \"$C/backups\""
check state-emptied      "[ -z \"\$(S)\" ]"
check own-plugin-kept    "grep -q mine@known \"$H/fake-plugins\" && grep -q extra@known \"$H/fake-plugins\""

# --- an ECC skill that becomes one of the repo's own: the new link survives the clean-up
full_lists; new_home; run --profile ai-pc; mkdir -p "$R/skills/folder"
sed -i '/folder/d' "$P/ecc.txt"; echo 'skill folder' >> "$P/own.txt"; run || bad "ecc-to-own exit"
check ecc-to-own-linked    "[ -L \"$C/skills/folder\" ] && ! S | grep -q '^ecc.*folder'"
rm -r "$R/skills/folder"

# --- failures
full_lists; new_home; echo 'plugin install good@market' > "$T/fail"
run --profile ai-pc; rc=$?
check failed-install-reported "[ $rc -eq 1 ] && grep -q 'FAILED: plugin good@market' '$T/run.log' && ! S | grep -q good@market"
: > "$T/fail"; run || bad "retry exit"
check failed-install-retried  "S | grep -q good@market"
sed -i '/^good@/d' "$P/plugins.txt"; echo 'plugin uninstall' > "$T/fail"; run; rc=$?
check failed-removal-kept     "[ $rc -eq 1 ] && S | grep -q good@market"
: > "$T/fail"; : > "$T/seen.txt"; rm "$P/plugins.txt"; mkdir "$P/plugins.txt"; run; rc=$?
check unreadable-list         "[ $rc -eq 1 ] && grep -q 'plugins.txt cannot be read' '$T/run.log' && [ $(seen uninstall) -eq 0 ]"
rmdir "$P/plugins.txt"; reset_lists; rm "$C/.claude-setup-profile"; : > "$T/seen.txt"; before=$(S); run
check no-profile-no-claude    "! grep -q '^claude' '$T/seen.txt' && [ \"\$(S)\" = \"$before\" ]"

# removed by hand before its line went: that is a finished removal, not a failure
full_lists; new_home; run --profile ai-pc
sed -i '/^good@/d' "$H/fake-plugins"; : > "$H/fake-mcp"; sed -i '/^good@/d' "$P/plugins.txt"; echo none > "$P/mcp.txt"
echo 'claude plugin list' > "$T/fail"; run
check unsure-removal-kept     "S | grep -q good@market"
: > "$T/fail"; run; rc=$?
check already-gone-forgotten  "[ $rc -eq 0 ] && ! S | grep -qE 'good@market|^mcp'"
reset_lists

# --- private post-install step
new_home; mkdir -p "$C/claude-setup.local"
echo 'echo post-install ran >> "$T/seen.txt"; [ ! -s "$T/fail" ]' > "$C/claude-setup.local/post-install.sh"
run; run --profile ai-pc --offline; run --profile ai-pc --dry-run
check post-install-skipped "[ $(seen '^post-install ran') -eq 0 ] && grep -q 'dry-run.*post-install.sh' '$T/run.log'"
run || bad "post-install exit"
check post-install-ran     "[ $(seen '^post-install ran') -eq 1 ]"
echo nothing-matches > "$T/fail"; run; rc=$?
check post-install-fails   "[ $rc -eq 1 ] && grep -q 'FAILED: post-install' '$T/run.log'"

# --- instructions and settings
new_home; hooks() { grep -cF -- "$1" "$C/settings.json"; }
mkdir -p "$C"; printf '{"hooks": {"UserPromptSubmit": [{"hooks": [{"type": "command", "command": "codegraph prompt-hook"}]}]}}' > "$C/settings.json"
run --offline
check no-profile-two-line-stub "[ \$(wc -l < \"$C/CLAUDE.md\") -eq 2 ]"
check no-profile-hooks         "[ $(hooks 'codegraph prompt-hook') -eq 1 ] && [ $(hooks codegraph-ensure.sh) -eq 0 ]"
run --profile ai-pc --offline; stub_backups=$(find "$C/backups" -name CLAUDE.md | wc -l); run --offline
check profile-stub         "[ \$(wc -l < \"$C/CLAUDE.md\") -eq 3 ] && tail -1 \"$C/CLAUDE.md\" | grep -q '^@.*/profiles/ai-pc/CLAUDE.md$'"
check profile-stub-stable  "[ \$(find \"$C/backups\" -name CLAUDE.md | wc -l) -eq $stub_backups ]"
check profile-hooks-once   "[ $(hooks 'codegraph prompt-hook') -eq 1 ] && [ $(hooks codegraph-ensure.sh) -eq 1 ] && [ $(hooks simplify-gate-reset.sh) -eq 1 ]"

# --- a machine whose only Python is called python3
new_home; mkdir -p "$T/py3"; real_python=$(command -v python || command -v python3)
printf '#!/usr/bin/env bash\nexec "%s" "$@"\n' "$real_python" > "$T/py3/python3"; chmod +x "$T/py3/python3"
system_only="$T/py3:/usr/bin:/bin$(p=$(command -v powershell.exe) && printf ':%s' "$(dirname "$p")")"
PATH="$system_only" HOME="$H" USERPROFILE="$(wp "$H")" bash "$R/install.sh" --offline > "$T/run.log" 2>&1
check python3-is-enough "grep -q statusline-command \"$C/settings.json\""

exit $fail

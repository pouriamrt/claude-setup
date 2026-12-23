#!/usr/bin/env bash
# Install claude-setup into ~/.claude. Safe to re-run; re-run after `git pull` to update.
# Usage: bash install.sh [--profile <name>] [--dry-run] [--check] [--update] [--offline]
#   --dry-run  print what would change        --check    report drift, change nothing
#   --update   reinstall third-party skills   --offline  skip all network installs
#   --profile  use the lists in profiles/<name>/ instead of manifest/; remembered for later runs
set -u

REPO=$(cd "$(dirname "$0")" && pwd)
C="$HOME/.claude"
TS=$(date +%Y%m%d-%H%M%S)
BACKUP="$C/backups/claude-setup-$TS"
OWNED="$C/.claude-setup-owned"
STUB_MARK="<!-- claude-setup stub: managed by install.sh -->"
LEGACY='\.claude/hooks/(simplify-gate|simplify-gate-reset|simplify-rearm|memory-reminder|prose-gate|prose-gate-track)\.(sh|py)'

DRY=0 CHECK=0 UPDATE=0 OFFLINE=0 WANT_PROFILE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY=1 ;; --check) CHECK=1 ;; --update) UPDATE=1 ;; --offline) OFFLINE=1 ;;
    --profile|--profile=*)
      if [ "$1" = --profile ]; then shift; WANT_PROFILE=${1:-}; else WANT_PROFILE=${1#*=}; fi
      [ -n "$WANT_PROFILE" ] || { echo "--profile needs a name" >&2; exit 64; } ;;
    -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 64 ;;
  esac
  shift
done

is_windows() { case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) return 0 ;; esac; return 1; }
winpath() { if is_windows; then cygpath -w "$1"; else printf '%s' "$1"; fi; }
mixpath() { if is_windows; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
real() { (cd "$1" 2>/dev/null && pwd -P); }
# Claude Code reads ~/.claude through Node, which resolves home from USERPROFILE on Windows,
# and honours CLAUDE_CONFIG_DIR over both. Refuse to install somewhere Claude won't look.
if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then
  echo "claude-setup: CLAUDE_CONFIG_DIR is set ($CLAUDE_CONFIG_DIR); Claude Code reads that, not ~/.claude." >&2
  echo "Unset it, or install by hand. Nothing changed." >&2; exit 2
fi
if is_windows && [ -n "${USERPROFILE:-}" ] && [ "$(real "$(cygpath -u "$USERPROFILE")")" != "$(real "$HOME")" ]; then
  echo "claude-setup: HOME ($HOME) and USERPROFILE ($USERPROFILE) are different folders." >&2
  echo "Claude Code uses USERPROFILE. Re-run as: HOME=\"\$(cygpath -u \"\$USERPROFILE\")\" bash install.sh. Nothing changed." >&2
  exit 2
fi
is_windows && export USERPROFILE="$(winpath "$HOME")"

. "$REPO/scripts/profile-lib.sh"
resolve_profile "$WANT_PROFILE"

summary=() failures=()
note() { summary+=("$1"); echo "  $1"; }
fail() { failures+=("$1"); note "FAILED: $1"; }
run() { if [ $DRY -eq 1 ]; then echo "  [dry-run] $*"; else "$@"; fi; }

backup() { # move a path into this run's backup dir, keeping its path under ~/.claude
  local rel=${1#"$C"/} dest
  dest="$BACKUP/$rel"
  run mkdir -p "$(dirname "$dest")"
  run mv "$1" "$dest"
  note "backed up $rel -> backups/claude-setup-$TS/$rel"
}

link_dir() { # link_dir <repo-src> <dst>: directory junction (Windows) or symlink
  local src=$1 dst=$2
  if [ -L "$dst" ] && [ "$(real "$dst")" = "$(real "$src")" ]; then return 0; fi
  local moved=""
  if [ -L "$dst" ]; then note "relinking ${dst#"$C"/} (was -> $(real "$dst"))"; run rm "$dst"  # removes the link, never the target
  elif [ -e "$dst" ]; then backup "$dst"; moved="$BACKUP/${dst#"$C"/}"; fi
  run mkdir -p "$(dirname "$dst")"
  if is_windows; then
    # PowerShell junction: no admin needed, survives spaces (cmd //c mklink mangles args under MSYS).
    if [ $DRY -eq 1 ]; then echo "  [dry-run] junction $dst -> $src"
    else
      CS_DST=$(winpath "$dst") CS_SRC=$(winpath "$src") powershell.exe -NoProfile -NonInteractive \
        -Command 'New-Item -ItemType Junction -Path $env:CS_DST -Target $env:CS_SRC | Out-Null' \
        || { fail "junction ${dst#"$C"/}"; [ -n "$moved" ] && mv "$moved" "$dst"; return 1; }
    fi
  else
    run ln -s "$src" "$dst"
  fi
  local label=${src#"$REPO"/}; [ "$label" = "$src" ] && label=${src#"$HOME"/} || label="repo/$label"
  note "linked ${dst#"$C"/} -> $label"
}

copy_owned() { # copy_owned <rel-path>: repo file -> ~/.claude, recorded as installer-owned
  local rel=$1 src="$REPO/$1" dst="$C/$1"
  [ -f "$src" ] || { fail "$rel is not in this repo"; return 1; }
  if [ -f "$dst" ] && cmp -s "$src" "$dst"; then :
  else
    [ -f "$dst" ] && backup "$dst"   # local edits or a foreign file: keep a copy
    run mkdir -p "$(dirname "$dst")"
    run cp "$src" "$dst"
    note "copied $rel"
    [[ $rel != commands/* ]] || [ $DRY -eq 1 ] || record command "$(basename "$rel" .md)" "$(fingerprint "$dst")"
  fi
  [ $DRY -eq 1 ] || grep -qx "$rel" "$OWNED" 2>/dev/null || echo "$rel" >> "$OWNED"
}

own_files() { # repo files copied (not linked) into ~/.claude
  echo statusline-command.sh
  own_names command | sed 's|.*|commands/&.md|'
}

import_path() { # path for an @import line: ~/-relative when under HOME; spaces escaped as "\ "
  local p; p=$(mixpath "$1"); local h; h=$(mixpath "$HOME")
  case "$p" in "$h"/*) p="~/${p#"$h"/}" ;; esac
  printf '%s' "${p// /\\ }"
}

install_stub() {
  local want
  want=$(printf '%s\n@%s/CLAUDE.md\n' "$STUB_MARK" "$(import_path "$REPO")")
  [ -z "$PROFILE" ] || want+=$'\n'"@$(import_path "$LISTS")/CLAUDE.md"
  if [ -f "$C/CLAUDE.md" ] && [ "$(cat "$C/CLAUDE.md")" = "$want" ]; then return 0; fi
  [ -f "$C/CLAUDE.md" ] && backup "$C/CLAUDE.md"   # user text or a hand-edited stub
  [ $DRY -eq 1 ] || printf '%s\n' "$want" > "$C/CLAUDE.md"
  note "wrote CLAUDE.md stub (imports repo CLAUDE.md)"
  if [ ! -f "$C/CLAUDE.personal.md" ]; then
    [ $DRY -eq 1 ] || printf '%s\n' "# Personal layer (this machine only)" "" \
      "Machine-specific instructions go here. Imported by the claude-setup CLAUDE.md; never committed." \
      > "$C/CLAUDE.personal.md"
    note "created empty CLAUDE.personal.md"
  fi
}

PY=""
find_python() { local t; for t in python py python3; do command -v $t >/dev/null && { PY=$t; break; }; done; }
prereqs() {
  if [ "$(uname -s)" = Linux ]; then
    for t in python git npx jq uv; do command -v $t >/dev/null || note "missing: $t -> bash bootstrap.sh"; done
    return
  fi
  [ -n "$PY" ] || note "missing: python -> install Python 3 (settings merge and prose-gate need it)"
  command -v git >/dev/null || note "missing: git -> winget install Git.Git"
  command -v npx >/dev/null || note "missing: node/npx -> install Node 22+ (third-party skills need it)"
  command -v jq  >/dev/null || note "missing: jq -> winget install jqlang.jq (status line needs it)"
  command -v uv  >/dev/null || note "missing: uv -> winget install astral-sh.uv (Python defaults use it)"
}

merge_settings() {
  [ -n "$PY" ] || { note "skipped settings merge (no python)"; return; }
  local args=(--base "$(winpath "$REPO/settings.base.json")" --target "$(winpath "$C/settings.json")"
              --legacy-hook-pattern "$LEGACY")
  # The prompt hook runs `codegraph` itself, so only a profile that ships it may claim that entry.
  [ -z "$PROFILE" ] || args+=(--extra "$(winpath "$LISTS/settings.json")" --legacy-hook-pattern '^codegraph prompt-hook$')
  [ $DRY -eq 1 ] && args+=(--dry-run)
  local out; out=$("$PY" "$REPO/scripts/merge_settings.py" "${args[@]}" 2>&1)
  local rc=$?
  [ $DRY -eq 1 ] && { echo "  [dry-run] settings merge (rc $rc)"; return; }
  if [ $rc -ne 0 ]; then fail "settings merge: ${out##*$'\n'}"; else note "settings: ${out##*$'\n'}"; fi
}

skill_present() { [ -e "$C/skills/$1" ] || [ -e "$HOME/.agents/skills/$1" ]; }

install_skills_manifest() {
  command -v npx >/dev/null || { note "skipped skills.txt (no npx)"; return; }
  local repo skill aliases a present
  while read -r repo skill aliases; do
    present=""; for a in "$skill" $aliases; do skill_present "$a" && present=$a; done
    [ -L "$C/skills/${present:-$skill}" ] && continue   # linked skill: update it at its source
    if [ -n "$present" ] && [ $UPDATE -eq 0 ]; then continue; fi
    if run npx -y skills add "$repo" -s "$skill" -g -a claude-code -y --copy < /dev/null > /dev/null 2>&1; then
      note "skill $skill <- $repo"
      [ $DRY -eq 1 ] || rm -rf "$C/skills/$skill/.claude-plugin"   # with a plugin manifest the skill loads twice
      [ -n "$present" ] || record skill "$skill" "$repo"
    else fail "skill $skill <- $repo (run: npx skills add $repo -s $skill -g -a claude-code)"; fi
  done < <(list_lines skills.txt)
}

install_clone_manifest() {
  command -v git >/dev/null || { note "skipped clone.txt (no git)"; return; }
  local repo dest subs d s link had
  while read -r repo dest subs; do
    d="$HOME/.agents/skills/$dest"
    if [ ! -d "$d/.git" ]; then
      run mkdir -p "$(dirname "$d")"
      run git clone -q --depth 1 "https://github.com/$repo.git" "$d" < /dev/null && note "cloned $repo" \
        || { fail "clone $repo"; continue; }
    elif [ $UPDATE -eq 1 ]; then run git -C "$d" pull -q --ff-only && note "updated $repo"; fi
    for s in $subs; do
      skill_present "$(basename "$s")" && [ ! -L "$C/skills/$(basename "$s")" ] && continue
      link="$C/skills/$(basename "$s")"; had=0; [ ! -L "$link" ] || had=1
      link_dir "$d/$s" "$link" && [ $had -eq 0 ] && record clone "$(basename "$s")" "$repo"
    done
  done < <(list_lines clone.txt)
}

install_ecc_manifest() {
  command -v git >/dev/null || { note "skipped ecc.txt (no git)"; return; }
  local tmp p need=()
  while read -r p; do
    if [ -e "$C/$p" ] && [ $UPDATE -eq 0 ]; then continue; fi
    need+=("$p")
  done < <(list_lines ecc.txt)
  [ ${#need[@]} -eq 0 ] && return
  if [ $DRY -eq 1 ]; then echo "  [dry-run] fetch ${#need[@]} ECC files"; return; fi
  tmp=$(mktemp -d)
  if ! git clone -q --depth 1 --filter=blob:none --sparse \
       https://github.com/affaan-m/everything-claude-code.git "$tmp/ecc" 2>/dev/null; then
    fail "clone everything-claude-code"; rm -rf "$tmp"; return
  fi
  git -C "$tmp/ecc" sparse-checkout set --no-cone "${need[@]}" 2>/dev/null
  for p in "${need[@]}"; do
    if [ -e "$tmp/ecc/$p" ]; then
      if [ -e "$C/$p" ] && ! diff -rq "$tmp/ecc/$p" "$C/$p" > /dev/null 2>&1; then backup "$C/$p"
      elif [ -e "$C/$p" ]; then continue; fi
      mkdir -p "$(dirname "$C/$p")"
      cp -r "$tmp/ecc/$p" "$C/$p" && record ecc "$p" "$(fingerprint "$C/$p")" || fail "copy ECC $p"
    else fail "ECC $p (not upstream)"; fi
  done
  note "ECC: ${#need[@]} item(s) installed"
  rm -rf "$tmp"
}

install_tools_manifest() {
  local bin hint cmd skill had
  while IFS='|' read -r bin hint cmd; do
    if ! command -v "$bin" >/dev/null; then note "missing: $bin -> $hint"; continue; fi
    [ -n "$cmd" ] || continue
    skill=$(tool_skill "$bin"); had=0; ! skill_present "$skill" || had=1
    if [ $had -eq 1 ] && [ $UPDATE -eq 0 ]; then continue; fi
    if run $cmd < /dev/null > /dev/null 2>&1; then
      note "skill via $bin"; [ $had -eq 1 ] || record toolskill "$bin" "$cmd"
    else fail "$cmd"; fi
  done < <(list_lines tools.txt)
}

do_check() {
  local p rel
  echo "Links:"
  for p in "$C"/rules/* "$C/hooks/shared" "$C"/skills/*; do
    [ -L "$p" ] || continue
    case "$(real "$p")" in "$(real "$REPO")"*) echo "  ${p#"$C"/} -> repo" ;; esac
  done
  echo "Copies:"
  while read -r rel; do
    if [ ! -f "$C/$rel" ]; then echo "  MISSING $rel"
    elif ! cmp -s "$REPO/$rel" "$C/$rel"; then echo "  DRIFT $rel (installed copy differs from repo)"
    else echo "  ok $rel"; fi
  done < <(own_files)
  grep -qF "$STUB_MARK" "$C/CLAUDE.md" 2>/dev/null && echo "CLAUDE.md: stub ok" || echo "CLAUDE.md: DRIFT (not the claude-setup stub)"
  [ -z "$PROFILE" ] || check_profile
}

find_python
[ $CHECK -eq 1 ] && { do_check; exit 0; }

echo "claude-setup: installing from $REPO into $C"
mkdir -p "$C"
save_profile
# Leak gate for commits made from this clone (local git config is not cloned).
if git -C "$REPO" rev-parse --git-dir > /dev/null 2>&1 && [ "$(git -C "$REPO" config core.hooksPath)" != .githooks ]; then
  run git -C "$REPO" config core.hooksPath .githooks && note "enabled leak-scan pre-commit hook in the repo"
fi
prereqs
if [ -n "$PROFILE" ] && [ ! -f "$C/leak-denylist.txt" ]; then
  note "leak-denylist.txt is missing: private names will not be blocked in commits"
fi
install_stub
for d in "$REPO"/rules/*/; do link_dir "${d%/}" "$C/rules/$(basename "$d")"; done
link_dir "$REPO/hooks" "$C/hooks/shared"
while read -r s; do
  [ -d "$REPO/skills/$s" ] || { fail "skills/$s is not in this repo"; continue; }
  had=0; [ ! -L "$C/skills/$s" ] || had=1
  link_dir "$REPO/skills/$s" "$C/skills/$s" && [ $had -eq 0 ] && record own "$s" "skills/$s"
done < <(own_names skill)
while read -r f; do copy_owned "$f"; done < <(own_files)
merge_settings
if [ $OFFLINE -eq 0 ]; then
  install_skills_manifest
  install_clone_manifest
  install_ecc_manifest
  install_tools_manifest
  install_plugins
  install_mcp
  post_install
fi
remove_unlisted

echo
if [ ${#failures[@]} -gt 0 ]; then
  echo "claude-setup: finished with ${#failures[@]} failure(s):"; printf '  - %s\n' "${failures[@]}"
  exit 1
fi
echo "claude-setup: done (${#summary[@]} change(s) or notes). Restart Claude Code to load them."
if [ -f "$LISTS/logins.txt" ] && [ $DRY -eq 0 ]; then echo; cat "$LISTS/logins.txt"; fi

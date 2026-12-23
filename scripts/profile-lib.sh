# shellcheck shell=bash
# Sourced by install.sh. A profile is a folder of lists, profiles/<name>/, read instead of manifest/.

PROFILE="" LISTS="$REPO/manifest"
PROFILE_FILE="$C/.claude-setup-profile"   # the saved choice
LOCAL="$C/claude-setup.local"             # private lists, same file names, never in the repo
STATE="$C/.claude-setup-state"            # what this installer put here: kind<TAB>name<TAB>detail

resolve_profile() { # resolve_profile <name or empty>: empty means the saved choice, if any
  local name=$1
  [ -n "$name" ] || { [ -f "$PROFILE_FILE" ] && name=$(tr -d '\r\n' < "$PROFILE_FILE"); }
  [ -n "$name" ] || return 0
  if [[ ! $name =~ ^[A-Za-z0-9_-]+$ ]] || [ ! -d "$REPO/profiles/$name" ]; then
    echo "claude-setup: no profile named '$name'. Profiles: $(ls "$REPO/profiles" | tr '\n' ' ')" >&2
    echo "Nothing changed." >&2; exit 64
  fi
  PROFILE=$name LISTS="$REPO/profiles/$name"
}

save_profile() {
  [ -n "$PROFILE" ] && [ $DRY -eq 0 ] || return 0
  printf '%s\n' "$PROFILE" > "$PROFILE_FILE"
}

list_lines() { # list_lines <file>: usable lines of a list, then of its private counterpart
  local f
  for f in "$LISTS/$1" ${PROFILE:+"$LOCAL/$1"}; do
    [ -f "$f" ] && { cat "$f"; echo; }
  done | sed 's/\r$//; s/^[[:space:]]*//; s/[[:space:]]*$//' | grep -vE '^(#.*|none)?$'
}

own_names() { # own_names skill|command: which of the repo's own ones to install
  if [ -n "$PROFILE" ]; then list_lines own.txt | awk -v kind="$1" '$1 == kind { print $2 }'
  elif [ "$1" = command ]; then (cd "$REPO/commands" && ls *.md | grep -v NOTICE.md | sed 's/\.md$//')
  else (cd "$REPO/skills" && ls | grep -vx video-analyzer)   # uploads videos to Google: profiles opt in
  fi
}

# --- what was installed. Only items recorded here are ever removed, and only with a profile.

forget() { # forget <kind> <name>
  [ -f "$STATE" ] || return 0
  awk -F'\t' -v k="$1" -v n="$2" '!($1 == k && $2 == n)' "$STATE" > "$STATE.tmp" && mv "$STATE.tmp" "$STATE"
}

record() { # record <kind> <name> <detail>
  [ -n "$PROFILE" ] && [ $DRY -eq 0 ] || return 0
  forget "$1" "$2"; printf '%s\t%s\t%s\n' "$1" "$2" "$3" >> "$STATE"
}

fingerprint() { if [ -d "$1" ]; then echo dir; else sha256sum < "$1" | cut -d' ' -f1; fi; }

tool_skill() { if [ "$1" = playwright-cli ]; then echo "$1"; else echo "${1%-cli}"; fi; }

# --- plugins and MCP servers

json_lines() { # json_lines <python expression over d>: one line per element of the JSON list on stdin
  "$PY" -c "import json, sys; d = json.load(sys.stdin); print(*($1), sep='\n')" 2>/dev/null | tr -d '\r'
}
plugin_ids() { # plugin_ids user|synced: ids installed in that scope; fails when claude cannot say
  local out; out=$(claude plugin list --json < /dev/null 2>/dev/null) && [ -n "$out" ] || return 1
  printf '%s' "$out" | json_lines "p['id'] for p in d if p['scope'] == '$1' and not p['id'].endswith(('@builtin', '@skills-dir'))"
}

install_plugins() {
  [ -n "$(list_lines plugins.txt)" ] || return 0
  command -v claude >/dev/null && [ -n "$PY" ] || { fail "plugins need claude and python"; return; }
  local have markets id repo state
  have=$(plugin_ids user) || { fail "claude plugin list"; return; }
  markets=$(claude plugin marketplace list --json < /dev/null 2>/dev/null | json_lines "m['name'] for m in d")
  if [ $UPDATE -eq 1 ]; then run claude plugin marketplace update < /dev/null > /dev/null 2>&1 || fail "claude plugin marketplace update"; fi
  while read -r id repo state; do
    if grep -qxF "$id" <<< "$have"; then
      [ $UPDATE -eq 0 ] || run claude plugin update "$id" -s user < /dev/null > /dev/null 2>&1 || fail "plugin $id (update)"
      continue
    fi
    if [ $DRY -eq 1 ]; then echo "  [dry-run] install plugin $id <- $repo"; continue; fi
    if ! grep -qxF "${id#*@}" <<< "$markets"; then
      claude plugin marketplace add "$repo" < /dev/null > /dev/null 2>&1 || { fail "marketplace $repo (plugin $id)"; continue; }
      markets+=$'\n'${id#*@}
    fi
    claude plugin install "$id" -s user < /dev/null > /dev/null 2>&1 || { fail "plugin $id (run: claude plugin install $id)"; continue; }
    record plugin "$id" "$repo"; note "plugin $id <- $repo"
    [ "$state" != off ] || claude plugin disable "$id" -s user < /dev/null > /dev/null 2>&1 \
      || fail "plugin $id is on but listed as off (run: claude plugin disable $id)"
  done < <(list_lines plugins.txt)
}

install_mcp() {
  [ -n "$(list_lines mcp.txt)" ] || return 0
  command -v claude >/dev/null || { fail "MCP servers need claude"; return; }
  local name cmd
  while read -r name cmd; do
    claude mcp get "$name" < /dev/null > /dev/null 2>&1 && continue
    if [ $DRY -eq 1 ]; then echo "  [dry-run] add MCP server $name: $cmd"; continue; fi
    # shellcheck disable=SC2086  # the list holds a command and its arguments
    if claude mcp add -s user "$name" -- $cmd < /dev/null > /dev/null 2>&1; then
      record mcp "$name" "$cmd"; note "MCP server $name"
    else fail "MCP server $name"; fi
  done < <(list_lines mcp.txt)
}

post_install() { # optional private step, for tools that bring their own installer
  [ -n "$PROFILE" ] && [ -f "$LOCAL/post-install.sh" ] || return 0
  run bash "$LOCAL/post-install.sh" < /dev/null || fail "post-install.sh"
}

# --- removing what left the lists

drop_link() { if [ -L "$1" ]; then rm "$1"; elif [ -e "$1" ]; then note "kept ${1#"$C"/}: no longer the link this installer made"; fi; }

remove_item() { # remove_item <kind> <name> <detail>. An item that is already gone counts as removed.
  local path have
  case "$1" in
    plugin) claude plugin uninstall "$2" -s user < /dev/null > /dev/null 2>&1 \
              || { have=$(plugin_ids user) && ! grep -qxF "$2" <<< "$have"; } ;;
    mcp)    claude mcp remove -s user "$2" < /dev/null > /dev/null 2>&1 \
              || { plugin_ids user > /dev/null && ! claude mcp get "$2" < /dev/null > /dev/null 2>&1; } ;;   # plugin_ids: does claude work at all?
    skill)
      path="$C/skills/$2"   # a copy first: the user may have edited it
      if [ -e "$path" ]; then mkdir -p "$BACKUP/skills" && cp -rL "$path" "$BACKUP/skills/" || return 1; fi
      npx -y skills remove "$2" -g -a claude-code -y < /dev/null > /dev/null 2>&1; ! skill_present "$2" ;;
    clone|own) drop_link "$C/skills/$2" ;;
    toolskill)   # some tools keep the skill in ~/.agents and link to it: move both, or a re-added line looks installed
      for path in "$C/skills/$(tool_skill "$2")" "$HOME/.agents/skills/$(tool_skill "$2")"; do
        if [ -L "$path" ]; then rm "$path"; elif [ -e "$path" ]; then backup "$path"; fi
      done ;;
    ecc|command)
      path="$C/$2"; [ "$1" = ecc ] || path="$C/commands/$2.md"
      [ -e "$path" ] || return 0
      [ "$1" = ecc ] && [ -L "$path" ] && return 0   # ECC items are copies: a link is this repo's own skill of that name
      if [ -f "$path" ] && [ "$(fingerprint "$path")" = "$3" ]; then rm "$path"; else backup "$path"; fi ;;
    *) return 1 ;;
  esac
}

remove_unlisted() {
  [ -n "$PROFILE" ] && [ -f "$STATE" ] || return 0
  [ -n "$PY" ] || { fail "cannot compare the lists (no python)"; return; }
  local items errors line kind name detail
  errors=$(mktemp)
  items=$("$PY" "$(winpath "$REPO/scripts/reconcile.py")" --state "$(winpath "$STATE")" \
          --lists "$(winpath "$LISTS")" --local "$(winpath "$LOCAL")" 2> "$errors" | tr -d '\r')
  while read -r line; do fail "${line%$'\r'}"; done < "$errors"
  rm -f "$errors"
  while IFS=$'\t' read -r kind name detail; do
    [ -n "$kind" ] || continue
    case "$OFFLINE $kind" in "1 plugin"|"1 mcp"|"1 skill") continue ;; esac
    if [ $DRY -eq 1 ]; then echo "  [dry-run] would remove $kind $name"
    elif remove_item "$kind" "$name" "$detail"; then forget "$kind" "$name"; note "removed $kind $name"
    else fail "remove $kind $name"; fi
  done <<< "$items"
}

# --- --check

report() { # report <kind> <name> <command that succeeds when it is there...>
  local kind=$1 name=$2; shift 2
  LISTED+=$'\n'"$kind $name"
  if "$@" > /dev/null 2>&1; then printf '  %-16s%s %s\n' ok "$kind" "$name"
  else printf '  %-16s%s %s\n' MISSING "$kind" "$name"; fi
}
extra() { # extra <kind> <name>: installed; say so when no list asks for it
  grep -qxF "$1 $2" <<< "$LISTED" || printf '  %-16s%s %s\n' "not on the list" "$1" "$2"
}
any_skill() { local a; for a in "$@"; do skill_present "$a" && return 0; done; return 1; }

check_profile() {
  local LISTED="" plugins synced id a b rest s f
  echo "Profile $PROFILE:"
  plugins=$(plugin_ids user); synced=$(plugin_ids synced)
  while read -r id rest; do report plugin "$id" grep -qxF "$id" <<< "$plugins"; done < <(list_lines plugins.txt)
  while read -r a rest; do report mcp "$a" claude mcp get "$a" < /dev/null; done < <(list_lines mcp.txt)
  while read -r a b rest; do
    # shellcheck disable=SC2086  # aliases are separate words
    report skill "$b" any_skill "$b" $rest
    for s in $rest; do LISTED+=$'\n'"skill $s"; done
  done < <(list_lines skills.txt)
  while read -r a b rest; do for s in $rest; do report skill "${s##*/}" skill_present "${s##*/}"; done; done < <(list_lines clone.txt)
  while read -r s; do report skill "$s" skill_present "$s"; done < <(own_names skill)
  while IFS='|' read -r a b rest; do [ -z "$rest" ] || report skill "$(tool_skill "$a")" skill_present "$(tool_skill "$a")"; done < <(list_lines tools.txt)
  while read -r f; do
    case "$f" in skills/*) report skill "${f#skills/}" test -e "$C/$f" ;; *) report file "$f" test -e "$C/$f" ;; esac
  done < <(list_lines ecc.txt)
  while read -r s; do LISTED+=$'\n'"file commands/$s.md"; done < <(own_names command)   # reported above, under Copies

  while read -r id; do [ -z "$id" ] || extra plugin "$id"; done <<< "$plugins"
  for f in "$C"/skills/*; do [ -e "$f" ] && extra skill "${f##*/}"; done
  for f in "$C"/agents/*.md "$C"/commands/*.md; do [ -e "$f" ] && extra file "${f#"$C"/}"; done
  [ -z "$synced" ] || { echo "Plugins from your claude.ai account (turn them off there):"; sed 's/^/  /' <<< "$synced"; }
}

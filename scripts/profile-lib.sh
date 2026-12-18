# shellcheck shell=bash
# Sourced by install.sh. A profile is a folder of lists, profiles/<name>/, read instead of manifest/.

PROFILE="" LISTS="$REPO/manifest"
PROFILE_FILE="$C/.claude-setup-profile"   # the saved choice
LOCAL="$C/claude-setup.local"             # private lists, same file names, never in the repo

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

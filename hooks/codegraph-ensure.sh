#!/usr/bin/env bash
# SessionStart hook (async): give every git repo an up-to-date CodeGraph index.
# No index: build one. Index present: sync it. Silent; the last run's output is in <git-dir>/codegraph-ensure.log.
set -u
cat >/dev/null || true
command -v codegraph >/dev/null 2>&1 || exit 0
top=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
gitdir=$(git rev-parse --absolute-git-dir 2>/dev/null) || exit 0
[ "$top" = "$(cygpath -m "$HOME" 2>/dev/null || echo "$HOME")" ] && exit 0  # ~/.codegraph is CLI state, not an index

# Keep the index out of git, without touching the repo's own .gitignore.
if ! git -C "$top" check-ignore -q .codegraph/x; then
  exclude=$(git rev-parse --path-format=absolute --git-path info/exclude) && mkdir -p "$(dirname "$exclude")" && echo '.codegraph/' >> "$exclude"
fi

# Test for the database, not the folder: a killed init can leave the folder behind.
if [ -f "$top/.codegraph/codegraph.db" ]; then
  codegraph sync -q "$top"
else
  codegraph init -y "$top"
fi >"$gitdir/codegraph-ensure.log" 2>&1 </dev/null
exit 0

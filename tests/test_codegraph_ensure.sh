#!/usr/bin/env bash
# codegraph-ensure.sh: index a repo, never the home folder, nothing outside git.
set -u
HOOK="$(cd "$(dirname "$0")/.." && pwd)/hooks/codegraph-ensure.sh"
fail=0
check() { if eval "$2"; then echo "ok   [$1]"; else echo "FAIL [$1]"; fail=1; fi; }
export T; T=$(mktemp -d "${TMPDIR:-/tmp}/cg.XXXX"); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/h/repo" "$T/plain"
printf '#!/usr/bin/env bash\necho "$1" >> "$T/seen"\n' > "$T/bin/codegraph"; chmod +x "$T/bin/codegraph"
git init -q "$T/h"; git init -q "$T/h/repo"
run() { : > "$T/seen"; (cd "$1" && echo '{}' | HOME="$T/h" GIT_CEILING_DIRECTORIES="$T" PATH="${2-$T/bin:}$PATH" bash "$HOOK"); }

run "$T/h/repo"; check indexes-a-repo "[ $? -eq 0 ] && [ \"\$(cat '$T/seen')\" = init ]"
mkdir "$T/h/repo/.codegraph"; touch "$T/h/repo/.codegraph/codegraph.db"
run "$T/h/repo"; check syncs-an-index "[ \"\$(cat '$T/seen')\" = sync ]"
run "$T/h/repo"; check index-stays-out-of-git "[ -z \"\$(git -C '$T/h/repo' status --porcelain)\" ] && [ \$(grep -cx '.codegraph/' '$T/h/repo/.git/info/exclude') -eq 1 ]"
run "$T/h";      check skips-home     "[ $? -eq 0 ] && [ ! -s '$T/seen' ]"
run "$T/plain";     check skips-non-git  "[ $? -eq 0 ] && [ ! -s '$T/seen' ]"
exit $fail

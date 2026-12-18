#!/usr/bin/env bash
# bootstrap.sh without installing anything: the app table, the options, and runs against stand-ins.
# The installs themselves need a real Ubuntu 26.04.
set -u
unset TMPDIR
REPO=$(cd "$(dirname "$0")/.." && pwd)
APPS="$REPO/profiles/ai-pc/apps.tsv"
fail=0
check() { if eval "$2"; then echo "ok   [$1]"; else echo "FAIL [$1]"; fail=1; fi; }
export T; T=$(mktemp -d "/tmp/boot strap.XXXX"); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/home" "$T/repo/profiles/ai-pc"
printf 'ID=ubuntu\nVERSION_ID="26.04"\nVERSION_CODENAME=resolute\n' > "$T/os26"
printf 'ID=ubuntu\nVERSION_ID="24.04"\nVERSION_CODENAME=noble\n' > "$T/os24"

# --- the table and the functions match
rows=$(grep -vE '^(#|$)' "$APPS")
check six-filled-columns "! awk -F'\t' 'NF != 6 { print; next } { for (i = 1; i <= 6; i++) if (\$i == \"\") print }' <<< \"\$rows\" | grep ."
check known-groups "[ \"\$(cut -f1 <<< \"\$rows\" | sort -u | tr '\n' ' ')\" = 'ai base cloud docs rocm tools ' ]"
diff <(cut -f2 <<< "$rows" | sed 's/[-.]/_/g' | sort) \
     <(grep -oE '^install_[a-z0-9_]+' "$REPO/bootstrap.sh" | sed 's/^install_//' | sort) > "$T/diff"
check rows-match-functions "[ ! -s \"$T/diff\" ] || { cat \"$T/diff\"; false; }"

# --- stand-ins: sudo runs its command, apt-get and curl only log
fake() { { echo '#!/usr/bin/env bash'; echo 'echo "$(basename "$0") $*" >> "$T/seen"'; cat; } > "$T/bin/$1"; chmod +x "$T/bin/$1"; }
fake sudo <<'EOS'
case "$1" in -*) exit 0 ;; rm) rm -f "$T/etc/$(basename "${!#}")" ;; install) cp "${@: -2:1}" "$T/etc/$(basename "${!#}")" ;; tee) cat > "$T/etc/$(basename "$2")" ;; env) shift; while [[ $1 == *=* ]]; do shift; done; "$@" ;; *) "$@" ;; esac
EOS
fake apt-get <<'EOS'
case "$*" in *update*) [ ! -e "$T/etc/bad.sources" ] || exit 100 ;; *broken*) exit 1 ;; *install*) touch "$T/has-${!#}" ;; esac
EOS
fake dpkg < /dev/null
fake usermod < /dev/null
fake curl <<'EOS'
while [ $# -gt 0 ]; do [ "$1" = -o ] && echo key > "$2"; shift; done
EOS
mkdir -p "$T/etc"
boot() { : > "$T/seen"; PATH="$T/bin:$PATH" HOME="$T/home" OS_RELEASE="${RELEASE:-$T/os26}" bash "${B:-$REPO/bootstrap.sh}" "$@" > "$T/log" 2>&1; }

# --- options
boot --list
check list-has-every-row "[ \$(grep -c . \"$T/log\") -eq \$(( \$(wc -l <<< \"\$rows\") + 1 )) ] && ! grep -qE 'sudo|apt-get|curl -f' \"$T/seen\""
boot --skip nope; check unknown-group-64 "[ $? -eq 64 ]"
boot --wat;       check unknown-option-64 "[ $? -eq 64 ]"
boot --readme-table
tr -d '\r' < "$REPO/README.md" | sed -n '/<!-- apps:start -->/,/<!-- apps:end -->/p' | sed '1d;$d' > "$T/readme"
check readme-table-current "diff \"$T/readme\" <(tr -d '\r' < \"$T/log\")"
RELEASE="$T/os24" boot; rc=$?
check other-ubuntu-refused "[ $rc -eq 2 ] && grep -q '26.04' \"$T/log\" && ! grep -qE 'sudo|apt-get|curl -f' \"$T/seen\""

# --- runs on a small made-up table
B="$T/repo/bootstrap.sh"; cp "$REPO/bootstrap.sh" "$B"
row() { printf '%s\t%s\tp\ts\tu\ttest -e "$T/has-%s"\n' "$1" "$2" "$3"; }
cat >> "$B.fns" <<'EOS'
install_first()  { apt first; }
install_broken() { apt broken; }
install_vendor() { apt_repo vendor https://example.com/key https://example.com/apt stable main; apt vendor; }
install_bad()    { apt_repo bad https://example.com/key https://example.com/bad stable main && apt bad; }
install_gpu()    { apt gpu; }
EOS
sed -i "/^# --- run/r $B.fns" "$B"
{ row base first first; row base broken broken; row cloud bad bad; row cloud vendor vendor; row rocm gpu gpu; } > "$T/repo/profiles/ai-pc/apps.tsv"
boot --dry-run
check dry-run-changes-nothing "grep -q 'would install first' \"$T/log\" && ! grep -qE 'sudo|apt-get|curl -f' \"$T/seen\""
boot --skip rocm; rc=$?
check one-failure-named      "[ $rc -eq 1 ] && grep -q 'FAILED.*broken' \"$T/log\""
check rest-still-installed   "[ -e \"$T/has-first\" ] && [ -e \"$T/has-vendor\" ]"
check bad-repo-removed       "grep -q 'FAILED.*bad' \"$T/log\" && [ ! -e \"$T/etc/bad.sources\" ]"
check skipped-group          "[ ! -e \"$T/has-gpu\" ]"
check vendor-source-written  "grep -q 'Signed-By: /etc/apt/keyrings/vendor' \"$T/etc/vendor.sources\""
rm "$T/has-vendor"; boot --skip=rocm
check rerun-one-source       "[ \$(ls \"$T/etc\" | grep -c sources) -eq 1 ]"
check rerun-skips-installed  "! grep -q 'install.* first' \"$T/seen\""
sed -i '/broken/d;/bad/d' "$T/repo/profiles/ai-pc/apps.tsv"; boot; rc=$?
check clean-run-exit-0       "[ $rc -eq 0 ] && grep -qi reboot \"$T/log\" && grep -q 'install.sh --profile ai-pc' \"$T/log\""
boot
check unfinished-packages-first "[ \"\$(grep -E '^(dpkg|apt-get)' \"$T/seen\")\" = 'dpkg --configure -a' ]"
fake dpkg <<< 'exit 1'; boot; rc=$?
check unfinished-packages-reported "[ $rc -eq 1 ] && grep -q 'FAILED.*dpkg' \"$T/log\""
fake id <<< 'echo 0'; boot; rc=$?
check root-refused           "[ $rc -eq 2 ] && grep -qi root \"$T/log\""
exit $fail

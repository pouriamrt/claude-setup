#!/usr/bin/env bash
# Install the apps that the ai-pc profile expects, on Ubuntu 26.04. Safe to re-run: installed apps are skipped.
# Usage: bash bootstrap.sh [--list] [--dry-run] [--skip <group>]...
#   --list     every app with its purpose, source, update command and installed version
#   --dry-run  print what would be installed      --skip   leave out a group: base tools docs cloud ai rocm
# The apps are listed in profiles/ai-pc/apps.tsv; each has an install_<name> function here.
set -u

REPO=$(cd "$(dirname "$0")" && pwd)
APPS="$REPO/profiles/ai-pc/apps.tsv"
GROUPS_KNOWN=" base tools docs cloud ai rocm "
BIN="$HOME/.local/bin"
LOG="$HOME/.cache/claude-setup-bootstrap.log"
export PATH="$BIN:$PATH" NVM_DIR="$HOME/.nvm"

rows() { tr -d '\r' < "$APPS" | grep -vE '^(#|$)'; }
die() { echo "bootstrap: $1" >&2; exit "$2"; }

MODE=install SKIP=" "
while [ $# -gt 0 ]; do
  case "$1" in
    --list) MODE=list ;; --dry-run) MODE=dry ;; --readme-table) MODE=readme ;;
    --skip|--skip=*)
      if [ "$1" = --skip ]; then shift; g=${1:-}; else g=${1#*=}; fi
      [ -n "$g" ] && [[ $GROUPS_KNOWN == *" $g "* ]] || die "unknown group '$g'. Groups:$GROUPS_KNOWN" 64
      SKIP+="$g " ;;
    -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
    *) die "unknown option: $1" 64 ;;
  esac
  [ $# -eq 0 ] || shift
done

# --- helpers

fetch() { curl -fsSL --retry 3 -o "$2" "$1"; }

fetch_run() { # fetch_run <url> [NAME=value...]: download a vendor's installer completely, then run it
  local f url=$1; shift
  f=$(mktemp) && fetch "$url" "$f" && env "$@" bash "$f" < /dev/null; local rc=$?
  rm -f "$f"; return $rc
}

APT_READY=0
apt_update() { sudo apt-get update -qq -o DPkg::Lock::Timeout=600 && APT_READY=1; }
apt() {
  [ $APT_READY -eq 1 ] || apt_update || return 1
  sudo env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get install -y -qq -o DPkg::Lock::Timeout=600 "$@"
}

apt_repo() { # apt_repo <name> <key url> <repo url> <suite> <component>
  local key ext=gpg
  key=$(mktemp) && fetch "$2" "$key" || { rm -f "$key"; return 1; }
  grep -q 'BEGIN PGP' "$key" && ext=asc   # apt tells text keys from binary ones by the extension
  sudo install -D -m 0644 "$key" "/etc/apt/keyrings/$1.$ext" &&
    printf 'Types: deb\nURIs: %s\nSuites: %s\nComponents: %s\nArchitectures: amd64\nSigned-By: /etc/apt/keyrings/%s.%s\n' \
      "$3" "$4" "$5" "$1" "$ext" | sudo tee "/etc/apt/sources.list.d/$1.sources" > /dev/null && apt_update
  local rc=$?
  rm -f "$key"
  [ $rc -eq 0 ] || sudo rm -f "/etc/apt/sources.list.d/$1.sources"   # a broken source would fail every later apt call
  return $rc
}

github_asset() { # github_asset <owner/repo> <name regex> <file>: newest release that has the file, checksum verified
  local url digest
  read -r url digest < <(curl -fsSL --retry 3 "https://api.github.com/repos/$1/releases?per_page=30" | jq -r --arg re "$2" \
    '[sort_by(.prerelease)[] | select(.draft | not) | .assets[] | select(.name | test($re))][0] | "\(.browser_download_url) \(.digest)"')
  [[ ${url:-} == https://* && ${digest:-} == sha256:* ]] || { echo "no file with a checksum matches $2 in $1"; return 1; }
  fetch "$url" "$3" && echo "${digest#sha256:}  $3" | sha256sum -c --quiet
}

load_nvm() { set +u; . "$NVM_DIR/nvm.sh" "$@"; }

# nvm only sets PATH in interactive shells. Links make node, npx and npm-installed tools work
# for hooks and MCP servers too, however Claude Code was started.
link_node() (
  [ -s "$NVM_DIR/nvm.sh" ] || exit 0
  load_nvm --no-use
  node=$(nvm which default) && mkdir -p "$BIN" && ln -sfn "$(dirname "$node")"/* "$BIN/"
)

npm_g() { npm install -g "$@" < /dev/null && link_node; }
uv_tool() { uv tool install "$@"; }
gpu_groups() { sudo usermod -aG render,video "$(id -un)"; }

# --- one function per app, in the order of apps.tsv

install_git()           { apt git; }
install_curl()          { apt curl ca-certificates; }
install_jq()            { apt jq; }
install_ripgrep()       { apt ripgrep; }
install_tree()          { apt tree; }
install_unzip()         { apt unzip; }
install_ssh()           { apt openssh-client rsync; }
install_libatomic1()    { apt libatomic1; }
install_libnotify_bin() { apt libnotify-bin; }
install_gh()            { apt_repo github-cli https://cli.github.com/packages/githubcli-archive-keyring.gpg https://cli.github.com/packages stable main && apt gh; }
install_claude()        { fetch_run https://claude.ai/install.sh; }
install_uv()            { fetch_run https://astral.sh/uv/install.sh UV_NO_MODIFY_PATH=1; }
install_python()        { uv python install 3.14 --default; }
install_ruff()          { uv_tool ruff; }
install_ty()            { uv_tool ty; }
install_node() {
  fetch_run https://raw.githubusercontent.com/nvm-sh/nvm/v0.42.0/install.sh PROFILE="$HOME/.bashrc" &&
    (load_nvm --no-use; nvm install --lts && nvm alias default 'lts/*') && link_node
}
install_pnpm()          { npm_g pnpm; }
install_typescript()    { npm_g typescript@6 typescript-language-server; }   # 7 ships no tsserver
install_pyright()       { npm_g pyright; }
install_codegraph()     { npm_g @colbymchenry/codegraph; }
install_codex()         { npm_g @openai/codex; }
install_playwright_cli() { npm_g @playwright/cli; }
install_repomix()       { npm_g repomix; }
install_ast_grep()      { npm_g --allow-scripts=@ast-grep/cli @ast-grep/cli; }   # its install script fetches the program
# From GitHub on purpose: on PyPI, outlook-cli and agent-reach are other people's packages.
install_outlook()       { uv_tool git+https://github.com/pouriamrt/outlook-cli; }
install_teams()         { uv_tool git+https://github.com/pouriamrt/ms-teams-cli; }
install_agent_reach()   { uv_tool git+https://github.com/Panniantong/Agent-Reach; }
install_hf()            { uv_tool huggingface_hub; }
install_yt_dlp()        { uv_tool yt-dlp; }
install_sqlfluff()      { uv_tool sqlfluff; }
install_officecli() {
  local f; f=$(mktemp)
  apt libicu78 && github_asset iOfficeAI/OfficeCLI '^officecli-linux-x64$' "$f" && install -D -m 0755 "$f" "$BIN/officecli"; local rc=$?
  rm -f "$f"; return $rc
}
install_bun()           { fetch_run https://bun.sh/install && ln -sfn "$HOME/.bun/bin/"* "$BIN/"; }
install_ffmpeg()        { apt ffmpeg; }
install_poppler()       { apt poppler-utils; }
install_pandoc()        { apt pandoc; }
install_texlive()       { apt texlive-latex-recommended texlive-latex-extra texlive-fonts-recommended texlive-xetex latexmk; }
install_chrome() {      # the package adds Google's apt repo itself
  local d; d=$(mktemp -d) && chmod 755 "$d"
  fetch https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb "$d/chrome.deb" && apt "$d/chrome.deb"; local rc=$?
  rm -rf "$d"; return $rc
}
install_docker() {
  apt_repo docker https://download.docker.com/linux/ubuntu/gpg https://download.docker.com/linux/ubuntu "$VERSION_CODENAME" stable &&
    apt docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
}
install_terraform()     { apt_repo hashicorp https://apt.releases.hashicorp.com/gpg https://apt.releases.hashicorp.com "$VERSION_CODENAME" main && apt terraform; }
install_gcloud()        { apt_repo google-cloud https://packages.cloud.google.com/apt/doc/apt-key.gpg https://packages.cloud.google.com/apt cloud-sdk main && apt google-cloud-cli; }
install_aws() {
  local d; d=$(mktemp -d)
  fetch https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip "$d/aws.zip" && unzip -q "$d/aws.zip" -d "$d" &&
    "$d/aws/install" -i "$HOME/.local/aws-cli" -b "$BIN" --update; local rc=$?
  rm -rf "$d"; return $rc
}
install_vulkan()        { apt mesa-vulkan-drivers libvulkan1 vulkan-tools libgomp1 && gpu_groups; }
install_llama_cpp() {
  local f dir="$HOME/.local/opt/llama.cpp"; f=$(mktemp)
  github_asset ggml-org/llama.cpp '-bin-ubuntu-vulkan-x64\.tar\.gz$' "$f" && rm -rf "$dir" && mkdir -p "$dir" "$BIN" &&
    tar -xzf "$f" -C "$dir" --strip-components=1 && ln -sfn "$dir/llama-cli" "$dir/llama-server" "$BIN/"; local rc=$?
  rm -f "$f"; return $rc
}
install_rocm() {
  apt_repo amdrocm https://stable.repo.amd.com/rocm/gpg/packages.gpg https://stable.repo.amd.com/rocm/core/packages/ubuntu2604/ stable main &&
    apt libatomic1 libquadmath0 amdrocm10.2-gfx1151 && gpu_groups
}

# --- run

if [ $MODE = readme ]; then
  echo "| App | Group | For | Installed from | Update |"; echo "|---|---|---|---|---|"
  rows | awk -F'\t' '{ printf "| %s | `%s` | %s | %s | `%s` |\n", $2, $1, $3, $4, $5 }'
  exit 0
fi
if [ $MODE = list ]; then
  printf '%-15s %-6s %-28s %-52s %-38s %s\n' APP GROUP INSTALLED FOR FROM UPDATE
  while IFS=$'\t' read -r group name purpose source update check; do
    version=$(bash -c "$check" 2>&1 < /dev/null) && version=$(head -1 <<< "$version" | cut -c1-28) || version="-"
    printf '%-15s %-6s %-28s %-52s %-38s %s\n' "$name" "$group" "$version" "$purpose" "$source" "$update"
  done < <(rows)
  exit 0
fi

. "${OS_RELEASE:-/etc/os-release}" 2>/dev/null
[ "${ID:-}" = ubuntu ] && [ "${VERSION_ID:-}" = 26.04 ] || die "needs Ubuntu 26.04 (this is ${ID:-unknown} ${VERSION_ID:-}). Nothing changed." 2
[ "$(id -u)" != 0 ] || die "run it as your own user, not as root; it calls sudo itself. Nothing changed." 2

if [ $MODE = install ]; then
  sudo true || die "needs sudo" 2   # not -v: sudo-rs asks for a password there even when none is needed
  (while sleep 60; do sudo -n true || exit; done) > /dev/null 2>&1 &   # long downloads outlast sudo's password timeout
  trap 'kill %1 2>/dev/null' EXIT
  mkdir -p "$(dirname "$LOG")" "$BIN"; : > "$LOG"
  echo "Full output: $LOG"
fi

installed=0 failed=()
if [ $MODE = install ]; then   # packages that an interrupted run left half-installed would pass the checks below
  sudo env DEBIAN_FRONTEND=noninteractive dpkg --configure -a >> "$LOG" 2>&1 < /dev/null ||
    { failed+=(dpkg); echo "FAILED: dpkg --configure -a (packages left half-installed, see the log)"; }
fi
while IFS=$'\t' read -r group name _ _ _ check <&3; do
  [[ $SKIP != *" $group "* ]] || continue
  if bash -c "$check" > /dev/null 2>&1 < /dev/null; then continue; fi
  if [ $MODE = dry ]; then echo "would install $name"; continue; fi
  echo "installing $name ..."; echo "== $name" >> "$LOG"
  if "install_${name//[-.]/_}" >> "$LOG" 2>&1 && bash -c "$check" >> "$LOG" 2>&1 < /dev/null; then installed=$((installed + 1))
  else failed+=("$name"); echo "FAILED: $name"; tail -5 "$LOG" | sed 's/^/    /'; fi
done 3< <(rows)
[ $MODE = install ] || exit 0
link_node >> "$LOG" 2>&1   # also after `nvm install` brought a newer Node

echo
if [ ${#failed[@]} -gt 0 ]; then
  echo "$installed installed, ${#failed[@]} FAILED: ${failed[*]}. Run bootstrap.sh again to retry them."; exit 1
fi
cat <<END
$installed installed, the rest was already there. Next:
  1. Reboot. GPU access and the new PATH start after that.
  2. bash install.sh --profile ai-pc
Optional: sudo usermod -aG docker $(id -un)
  Lets you run docker without sudo. Anyone in that group has root access to this machine.
END

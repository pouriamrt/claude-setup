# claude-setup

My Claude Code configuration, packaged so any machine can install it with one command: global instructions, rules, agents, slash commands, hooks, a status line and a curated set of skills.

Everything here is generic; anything personal stays in local files that never leave the machine.

## Install

There are two setups in this repo:

- **The default** has no plugins or MCP servers. I use it from Git Bash on Windows 11. CI runs its tests on Ubuntu; macOS is untested.
- **The `ai-pc` profile** is for a fresh Ubuntu 26.04 machine with an AMD GPU. It installs the apps as well, plus plugins and MCP servers. See [New Ubuntu machine](#new-ubuntu-machine-ai-pc).

The default:

```bash
git clone https://github.com/pouriamrt/claude-setup.git
cd claude-setup
bash install.sh
```

Restart Claude Code afterwards. To update later:

```bash
git pull && bash install.sh
```

Options: `--profile <name>` switches to a profile, `--dry-run` shows what would change, `--check` reports drift between the repo and what is installed, `--update` re-fetches third-party skills, `--offline` skips everything that needs the network.

### Prerequisites

The installer checks for these and tells you what is missing; it skips the steps that need a missing tool and carries on.

| Tool | Used for |
|---|---|
| git | cloning upstream skills |
| Python 3 | merging settings, prose-gate hook |
| Node 22+ (`npx`) | installing third-party skills |
| jq | status line |
| uv | the Python toolchain the rules ask Claude to use |

## New Ubuntu machine (`ai-pc`)

1. If you run AI models on an AMD APU, set the dedicated GPU memory in the BIOS to the minimum (0.5 GB). AMD recommends this; the GPU borrows the rest from system memory.
2. Install Ubuntu 26.04 LTS, then:

   ```bash
   sudo apt install -y git
   git clone https://github.com/pouriamrt/claude-setup.git
   cd claude-setup
   bash bootstrap.sh
   ```

3. Reboot. GPU access needs it.
4. Copy `~/.claude/leak-denylist.txt` and `~/.claude/claude-setup.local/` from your other machine, if you have them.
5. Install the Claude Code side:

   ```bash
   bash install.sh --profile ai-pc
   ```

6. Log in to the services it lists at the end.
7. Ask Claude to tune the GPU memory. It has a skill for that, `apu-memory-tuner`, and the change needs another reboot. Afterwards, delete its line from `profiles/ai-pc/skills.txt` and run `bash install.sh` again.

The profile is remembered, so later runs are `git pull && bash install.sh`.

In a fresh Ubuntu 26.04 under WSL, on a fast connection, `bootstrap.sh` took 7 minutes and 16 GB, and `install.sh` took 4 minutes. ROCm, Vulkan and the memory tuning have **not yet been run on a real AMD GPU**: the test system had none.

### Add or remove something

Each list in `profiles/ai-pc/` has one item per line. Add a line and run `bash install.sh` to install it. Delete the line and run it again to uninstall it.

| File | Holds |
|---|---|
| `plugins.txt` | Claude Code plugins; `off` at the end of a line installs one disabled |
| `skills.txt`, `clone.txt`, `ecc.txt`, `tools.txt` | Skills and agents from other repos and programs |
| `own.txt` | Which of this repo's skills and commands to install |
| `mcp.txt` | MCP servers |
| `apps.tsv` | Apps for `bootstrap.sh`; these are never uninstalled for you |
| `settings.json`, `CLAUDE.md` | Settings, hooks and instructions added on top of the shared ones |

The installer keeps a record of what it installed in `~/.claude/.claude-setup-state` and removes only those items. `--dry-run` shows removals first, and `--check` lists what is missing and what is installed but on no list. To empty a list on purpose, write `none` in it. A blank or missing list is treated as a mistake and removes nothing.

Plugins and connectors from your claude.ai account arrive when you log in. Turn off the ones you don't want there; `--check` shows the plugins.

### Items you don't want to publish

`~/.claude/claude-setup.local/` can hold files with the same names and formats as the profile's lists, for items whose names should stay off GitHub. It can also hold a `post-install.sh`, which runs after the installs; nothing it does is undone for you. The folder is read only when a profile is active.

## What install.sh does

- Stops without changing anything if `CLAUDE_CONFIG_DIR` is set, or if Git Bash's `HOME` and Windows' `USERPROFILE` point at different folders (Claude Code reads `USERPROFILE`).
- Turns on the repo's leak-scan pre-commit hook (`core.hooksPath`).
- Writes a short `~/.claude/CLAUDE.md` that imports this repo's `CLAUDE.md`, and the profile's if there is one. An existing file is moved to `~/.claude/backups/` first.
- Links `~/.claude/rules/*`, `~/.claude/hooks/shared` and the skills under `skills/` to this repo with directory junctions, so `git pull` updates them in place. Junctions need no admin rights.
- Copies `commands/*.md` and `statusline-command.sh` into `~/.claude` (single files can't be junctioned) and records them in `~/.claude/.claude-setup-owned`.
- Merges `settings.base.json` into `~/.claude/settings.json`. Keys in the base file win; every other key, including your own hooks, plugins and model choice, is left alone. A timestamped backup is written before any change.
- Installs third-party skills, agents and commands from their upstream repos (see below). Skills you already have are skipped unless you pass `--update`.

Without a profile, nothing is deleted. With one, an item whose line you deleted is uninstalled, and skills, edited agents and edited commands are copied to the backup folder first. Anything the installer replaces goes to `~/.claude/backups/claude-setup-<timestamp>/`.

## What's included

| Part | Contents |
|---|---|
| `CLAUDE.md` | Working style: short answers, action-first layout, smallest complete change, verify before claiming done; Python/TypeScript/SQL toolchain defaults |
| `rules/` | Engineering pipeline, agent orchestration, model choice, code-search routing, per-language rules (Python, TypeScript, C++) |
| `hooks/` | `simplify-gate` (nudges a simplification pass after 20+ changed lines), `prose-gate` (reminds you to de-AI written prose), `memory-reminder` (nudges saving project knowledge) |
| `commands/` | `/gloop` for bounded generate-verify-fix workflows, plus a few commands kept from everything-claude-code |
| `skills/` | `explain-work`, `c4-architecture-deck`, `downloading-meeting-transcripts`, `repomix`, `team-driven-development` (works best with the official superpowers plugin). `video-analyzer` comes only with a profile: it needs `uv` and a `GEMINI_API_KEY`, and it sends the video to Google |
| `statusline-command.sh` | Model, context use, rate limits and running tasks in the status line |
| `profiles/` | The `ai-pc` lists described above |
| `settings.base.json` | Output style, attribution off, agent teams on, auto permission mode, the hooks above |

### Pulled from upstream (not stored here)

Listed in `manifest/`, fetched at install time, credited to their authors:

- **Engineering:** `code-review`, `grilling`, `tdd` ([mattpocock/skills](https://github.com/mattpocock/skills)), `libcst-codemod` ([pouriamrt/libcst-codemod](https://github.com/pouriamrt/libcst-codemod)), and 22 agents, 35 commands and 11 language skills from [affaan-m/everything-claude-code](https://github.com/affaan-m/everything-claude-code)
- **Frontend:** `impeccable` ([pbakaus/impeccable](https://github.com/pbakaus/impeccable)), `shadcn` ([shadcn/ui](https://github.com/shadcn/ui)), `modern-web-guidance` ([GoogleChrome/modern-web-guidance](https://github.com/GoogleChrome/modern-web-guidance)), `design-taste-frontend` ([Leonxlnx/taste-skill](https://github.com/Leonxlnx/taste-skill))
- **Diagrams:** `archify` ([tt-a1i/archify](https://github.com/tt-a1i/archify))
- **Writing:** `humanizer` ([blader/humanizer](https://github.com/blader/humanizer)), `structural-humanizer` ([NulightJens/humanizer-stack](https://github.com/NulightJens/humanizer-stack))
- **Data and AI:** `dspy`, `chroma`, `faiss` ([Orchestra-Research/AI-Research-SKILLs](https://github.com/Orchestra-Research/AI-Research-SKILLs))
- **Microsoft 365:** `outlook-cli`, `teams-cli` ([pouriamrt/outlook-cli](https://github.com/pouriamrt/outlook-cli), [pouriamrt/ms-teams-cli](https://github.com/pouriamrt/ms-teams-cli)); `officecli` and `playwright-cli` skills come from those tools' own installers when the tools are on PATH

## Not included

The default setup leaves out plugins and MCP servers on purpose. They depend on accounts and network access that differ per machine, and some workplaces don't allow them. The shared instructions don't refer to any of them, so Claude won't reach for tools that aren't installed. Profiles can add them.

Claude's memory, claude.ai connectors, logins and API keys are never part of this repo.

No model is pinned either. Pick one per machine with `/model`; it is saved in your own `settings.json`, which the installer never overrides.

## Your personal layer

The shared `CLAUDE.md` ends by importing `~/.claude/CLAUDE.personal.md`. The installer creates it empty; put machine-specific notes there (local tools, paths, projects). It is never committed.

Personal hooks can sit in `~/.claude/hooks/` next to `shared/`, with their entries in your `settings.json`; the merge only manages entries that point into `hooks/shared/`.

## Apps for the `ai-pc` profile

`bash bootstrap.sh` installs these on Ubuntu 26.04. Groups can be left out with `--skip <group>`.

<!-- apps:start -->
| App | Group | For | Installed from | Update |
|---|---|---|---|---|
| git | `base` | Version control | Ubuntu | `sudo apt upgrade` |
| curl | `base` | Downloads | Ubuntu | `sudo apt upgrade` |
| jq | `base` | Reads JSON; the status line needs it | Ubuntu | `sudo apt upgrade` |
| ripgrep | `base` | Searches text in files | Ubuntu | `sudo apt upgrade` |
| tree | `base` | Prints folder layouts | Ubuntu | `sudo apt upgrade` |
| unzip | `base` | Unpacks the Bun and AWS installers | Ubuntu | `sudo apt upgrade` |
| ssh | `base` | SSH client and rsync, for remote machines | Ubuntu | `sudo apt upgrade` |
| libatomic1 | `base` | Library that Node and ROCm need | Ubuntu | `sudo apt upgrade` |
| libnotify-bin | `base` | Desktop notifications | Ubuntu | `sudo apt upgrade` |
| gh | `base` | GitHub from the terminal | GitHub's apt repo | `sudo apt upgrade` |
| claude | `base` | Claude Code | claude.ai installer | `claude update` |
| uv | `base` | Python versions, projects and tools | astral.sh installer | `uv self update` |
| python | `base` | Python 3.14, also as plain `python` | uv | `uv python upgrade 3.14` |
| ruff | `base` | Python linter and formatter | uv | `uv tool upgrade ruff` |
| ty | `base` | Python type checker | uv | `uv tool upgrade ty` |
| node | `base` | Node LTS and npm | nvm | `nvm install --lts --reinstall-packages-from=current && bash bootstrap.sh` |
| pnpm | `base` | JavaScript package manager | npm | `npm i -g pnpm@latest` |
| typescript | `base` | TypeScript 6 and its language server | npm | `npm i -g typescript@6 typescript-language-server@latest` |
| pyright | `base` | Python language server | npm | `npm i -g pyright@latest` |
| codegraph | `base` | Code search index for Claude | npm | `npm i -g @colbymchenry/codegraph@latest` |
| codex | `tools` | OpenAI's coding agent, used by the codex plugin | npm | `npm i -g @openai/codex@latest` |
| playwright-cli | `tools` | Drives a browser | npm | `npm i -g @playwright/cli@latest` |
| repomix | `tools` | Packs a repo into one file | npm | `npm i -g repomix@latest` |
| ast-grep | `tools` | Searches code by structure | npm | `npm i -g --allow-scripts=@ast-grep/cli @ast-grep/cli@latest` |
| outlook | `tools` | Outlook mail and calendar | pouriamrt/outlook-cli, through uv | `uv tool upgrade --all` |
| teams | `tools` | Microsoft Teams chats | pouriamrt/ms-teams-cli, through uv | `uv tool upgrade --all` |
| agent-reach | `tools` | Reads web pages and social sites | Panniantong/Agent-Reach, through uv | `uv tool upgrade --all` |
| hf | `tools` | Hugging Face models and datasets | uv | `uv tool upgrade huggingface_hub` |
| yt-dlp | `tools` | Downloads video and subtitles; the watch plugin needs it | uv | `uv tool upgrade yt-dlp` |
| sqlfluff | `tools` | SQL linter | uv | `uv tool upgrade sqlfluff` |
| officecli | `tools` | Word, Excel and PowerPoint files | iOfficeAI/OfficeCLI release | `rm ~/.local/bin/officecli && bash bootstrap.sh` |
| bun | `tools` | JavaScript runtime and test runner | bun.sh installer | `bun upgrade` |
| ffmpeg | `docs` | Video and audio | Ubuntu | `sudo apt upgrade` |
| poppler | `docs` | PDF tools | Ubuntu | `sudo apt upgrade` |
| pandoc | `docs` | Converts documents | Ubuntu | `sudo apt upgrade` |
| texlive | `docs` | LaTeX to PDF | Ubuntu | `sudo apt upgrade` |
| chrome | `docs` | Browser that the chrome-devtools server drives | Google's package | `sudo apt upgrade` |
| docker | `cloud` | Containers | Docker's apt repo | `sudo apt upgrade` |
| terraform | `cloud` | Infrastructure as code | HashiCorp's apt repo | `sudo apt upgrade` |
| gcloud | `cloud` | Google Cloud | Google's apt repo | `sudo apt upgrade` |
| aws | `cloud` | Amazon Web Services | AWS installer | `rm -r ~/.local/aws-cli ~/.local/bin/aws && bash bootstrap.sh` |
| vulkan | `ai` | GPU driver for Vulkan | Ubuntu | `sudo apt upgrade` |
| llama.cpp | `ai` | Runs language models on the GPU | llama.cpp's Vulkan release | `rm -r ~/.local/opt/llama.cpp && bash bootstrap.sh` |
| rocm | `rocm` | AMD's GPU software, for PyTorch | AMD's apt repo | `sudo apt upgrade` |
<!-- apps:end -->

## Editing

`~/.claude/rules/` and the linked skills are junctions into this repo, so editing them edits the repo. Commit and push from here, then `git pull && bash install.sh` on the other machines.

A pre-commit hook (`.githooks/pre-commit`, enabled by the installer) runs `scripts/leak-scan.sh`, which blocks commits containing user paths, email addresses or API tokens, and refuses to commit under a personal-looking git identity. It also reads an optional local denylist at `~/.claude/leak-denylist.txt` (one string per line) for names you never want published. The denylist is not in the repo, so copy it to each machine you commit from. CI runs the same scan on every push, without the denylist.

## Tests

```bash
bash tests/run_all.sh
```

The installer tests use throwaway home folders. CI runs everything on Ubuntu.

## License

MIT for the files in this repo. Vendored third-party files carry their own `NOTICE.md`; upstream skills keep their own licenses.

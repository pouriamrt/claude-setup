# claude-setup

My Claude Code configuration, packaged so any machine can install it with one command: global instructions, rules, agents, slash commands, hooks, a status line and a curated set of skills.

I use it to keep a personal machine and a work laptop in step. Everything here is generic; anything personal stays in local files that never leave the machine.

## Install

Windows 11 with Git Bash. (On macOS/Linux the installer uses symlinks instead of junctions; that path is untested.)

```bash
git clone https://github.com/pouriamrt/claude-setup.git
cd claude-setup
bash install.sh
```

Restart Claude Code afterwards. To update later:

```bash
git pull && bash install.sh
```

Options: `--dry-run` shows what would change, `--check` reports drift between the repo and what is installed, `--update` re-fetches third-party skills, `--offline` skips everything that needs the network.

### Prerequisites

The installer checks for these and tells you what is missing; it skips the steps that need a missing tool and carries on.

| Tool | Used for |
|---|---|
| git | cloning upstream skills |
| Python 3 | merging settings, prose-gate hook |
| Node 22+ (`npx`) | installing third-party skills |
| jq | status line |
| uv | the Python toolchain the rules ask Claude to use |

## What install.sh does

- Stops without changing anything if `CLAUDE_CONFIG_DIR` is set, or if Git Bash's `HOME` and Windows' `USERPROFILE` point at different folders (Claude Code reads `USERPROFILE`).
- Turns on the repo's leak-scan pre-commit hook (`core.hooksPath`).
- Writes a two-line `~/.claude/CLAUDE.md` that imports this repo's `CLAUDE.md`. An existing file is moved to `~/.claude/backups/` first.
- Links `~/.claude/rules/*`, `~/.claude/hooks/shared` and the skills under `skills/` to this repo with directory junctions, so `git pull` updates them in place. Junctions need no admin rights.
- Copies `commands/*.md` and `statusline-command.sh` into `~/.claude` (single files can't be junctioned) and records them in `~/.claude/.claude-setup-owned`.
- Merges `settings.base.json` into `~/.claude/settings.json`. Keys in the base file win; every other key, including your own hooks, plugins and model choice, is left alone. A timestamped backup is written before any change.
- Installs third-party skills, agents and commands from their upstream repos (see below). Skills you already have are skipped unless you pass `--update`.

Nothing is deleted. Anything the installer replaces goes to `~/.claude/backups/claude-setup-<timestamp>/`.

## What's included

| Part | Contents |
|---|---|
| `CLAUDE.md` | Working style: short answers, action-first layout, smallest complete change, verify before claiming done; Python/TypeScript/SQL toolchain defaults |
| `rules/` | Engineering pipeline, agent orchestration, model choice, code-search routing, per-language rules (Python, TypeScript, Go, C++) |
| `hooks/` | `simplify-gate` (nudges a simplification pass after 20+ changed lines), `prose-gate` (reminds you to de-AI written prose), `memory-reminder` (nudges saving project knowledge) |
| `commands/` | `/gloop` for bounded generate-verify-fix workflows, plus a few commands kept from everything-claude-code |
| `skills/` | `explain-work`, `c4-architecture-deck`, `downloading-meeting-transcripts`, `repomix`, `video-analyzer` (needs `uv` and a `GEMINI_API_KEY`; sends the video to Google), `team-driven-development` (works best with the official superpowers plugin) |
| `statusline-command.sh` | Model, context use, rate limits and running tasks in the status line |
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

Plugins, MCP servers, claude.ai connectors and memory are left out on purpose. They depend on accounts and network access that differ per machine, and some workplaces don't allow them. The instructions here don't refer to any of them, so Claude won't reach for tools that aren't installed.

No model is pinned either. Pick one per machine with `/model`; it is saved in your own `settings.json`, which the installer never overrides.

## Your personal layer

The shared `CLAUDE.md` ends by importing `~/.claude/CLAUDE.personal.md`. The installer creates it empty; put machine-specific notes there (local tools, paths, projects). It is never committed.

Personal hooks can sit in `~/.claude/hooks/` next to `shared/`, with their entries in your `settings.json`; the merge only manages entries that point into `hooks/shared/`.

## Editing

`~/.claude/rules/` and the linked skills are junctions into this repo, so editing them edits the repo. Commit and push from here, then `git pull && bash install.sh` on the other machines.

A pre-commit hook (`.githooks/pre-commit`, enabled by the installer) runs `scripts/leak-scan.sh`, which blocks commits containing user paths, email addresses or API tokens, and refuses to commit under a personal-looking git identity. It also reads an optional local denylist at `~/.claude/leak-denylist.txt` (one string per line) for names you never want published. CI runs the same scan on every push.

## Tests

```bash
bash tests/test_leak_scan.sh
python -m unittest tests/test_merge_settings.py
bash tests/test_install.sh      # installs into a throwaway home folder
python tests/test_prose_gate.py
node tests/gloop.test.mjs
```

## License

MIT for the files in this repo. Vendored third-party files carry their own `NOTICE.md`; upstream skills keep their own licenses.

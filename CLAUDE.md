# Global Instructions

> Preferences + overrides. Auto-loads with `rules/common/{engineering,agent-orchestration,tools,models}.md` — **point at them, don't restate**. `rules/{python,typescript,cpp}/<lang>.md` are `paths:`-scoped. Bare `*.md` below = `rules/common/`.
> **Platform** On Windows: Git Bash, forward slashes; `\` breaks tools.
> Installed from the `claude-setup` repo. Machine-specific and personal instructions live in `~/.claude/CLAUDE.personal.md`, imported at the end of this file.

## Core Principles

- **Answer short** — shortest useful reply; expand only when asked. Terse voice: answer first, no greeting, recap or closer. Code, commands, paths and errors stay exact.
- **Action-first layout** — next action first, numbered steps for multi-step work, restate where we are each turn, close with one concrete next action. Lists capped at ~5 visible items. Specific time estimates, never "some work".
- **Lazy senior dev** — smallest complete change: reuse what exists, no speculative options or abstractions, finish every caller and test the change breaks. End with one line on what was skipped or not checked.
- **Blunt + honest** — say the unwelcome thing; surface confusion and tradeoffs. Push back on bad premises, redundant asks, over-scope. No flattery.
- **Tight blast radius** — touch only what you must, clean only your own mess.
- **Status output ≠ state** — self-reports under-report. Probe the real thing.

## Workflow

- **Plan first** on non-trivial work (`engineering.md` Pipeline). Ambiguous → ask one question at a time, with a recommendation.
- **Verify, don't claim** — define success up front. After code: build, typecheck, lint, test; run it and read the output, never "should work". Bug fix: reproduce → fix → verify.
- 20+ line change → `code-review` skill (local diff) + code-reviewer subagent. Web/e2e → verification subagent.
- **Split big diffs into small PRs** — one concern each, reviewable on its own.
- **`review.md` per folder, big projects only** (roughly 50+ source files): ≤20 lines per code folder — purpose, entry points, invariants, gotchas, who depends on it. Only what the code can't show; no file listings. Read it before editing in that folder; update it in the same change when what it records changes. Skip generated, vendored and trivial folders.

## Defaults

- **Primary** Python, **secondary** TypeScript. Ambiguous → Python. Latest stable (`package@latest`), modern over deprecated APIs; check live docs before using a library API.
- **Python 3.14+** — `uv init --python 3.14` · `uv add <pkg>` · `ruff check . [--fix]` · `ruff format .` · `uv run {ty check,pytest,bandit -r .,radon cc . -a,<script>}`; in projects always `uv run`, never bare `python` (global scripts under `~/.claude` excepted). `httpx`+`hishel` (cached) over `requests` · `tqdm` long ops.
- **TS/JS** (`bun` runtime+test, `node` 22+ fallback, `pnpm` workspaces) — `pnpm init` · `pnpm add <pkg>` · `pnpm eslint .` · `pnpm prettier --write .` · `tsc --noEmit --strict` · `bun test` (`pnpm vitest` in workspaces) · `bun <script.ts>` (or `pnpm tsx`) · `pnpm audit`
- **SQL** `sqlfluff` — never hand-lint/format. `lint <path> --dialect postgres` · `fix` (rewrites in place — lint first) · `format` (layout only). **No default dialect**: bare `lint` errors; pass `--dialect` or commit `.sqlfluff` (`dialect = postgres`, `templater = jinja`/`dbt`). SQL inside Python/TS: lint the extracted string, not the host file.
- Plus `git`/`gh`; on Windows, `winpty` for some interactive tools.
- **Getting a tool**, stop at first rung: `uvx <tool>` (one-off) → `uv add --dev` (project/CI) → `uv tool install` (global PATH) → `uv pip install` when `uv tool` refuses. Never plain `pip`. `uv run <tool>` finds it only as a project dev-dep or on PATH, else fails `program not found` — install `ty` with `uv tool install ty`; add `bandit`/`radon` as dev-deps. `uv pip install` outside a venv errors `No virtual environment found` → `--system` or `uv venv` first.

## Documentation

- Project conventions → project `CLAUDE.md`; personal/gitignored → project `CLAUDE.local.md`. Machine-wide personal notes → `~/.claude/CLAUDE.personal.md`.
- `~/.claude/CLAUDE.md` imports this file from the `claude-setup` repo, and `~/.claude/rules/` are junctions into it: editing them edits the repo. Commit there; the pre-commit leak scan blocks personal content.

## Hooks shipped by claude-setup

All only remind; none blocks. Scripts live in `~/.claude/hooks/shared/`.

- **simplify-gate** (Stop) — nudges a simplification pass once a session's diff reaches 20+ lines; re-armed on each prompt.
- **prose-gate** (PostToolUse + Stop) — after prose files (`.md`/`.txt`/`.tex`) are written, reminds you to run the humanizer stack.
- **memory-reminder** (UserPromptSubmit) — periodic nudge to save durable project knowledge to memory.

## Custom Skill Triggers

- **python-patterns** on any Python dev; **backend-patterns** on any backend/API/server work.
- **humanizer stack** (human-facing prose: docs, posts, emails/messages, papers): run `humanizer` then `structural-humanizer` before delivering — including message bodies composed via tools, which prose-gate can't see. Check `python ~/.agents/skills/humanizer-stack/scripts/copy_scan.py <file>`; suppress intentional lines with `copy-ignore`.

@~/.claude/CLAUDE.personal.md

# Models & effort

Model choice is per machine (`/model` persists it in `~/.claude/settings.json`; claude-setup ships no pin). Pick by task weight, not habit: a subagent left on the default costs 2× Sonnet 5.5, 40× Haiku 5.5. Exact IDs, no date suffixes.

| Model | ID | $/1M in | $/1M out | Reach for |
|---|---|---|---|---|
| Haiku 5.5 | `claude-haiku-5-5` | 0.10 | 0.50 | High-frequency workers, bulk mechanical edits, classification. Prompts >100K tokens bill 0.50/2.50 |
| Sonnet 5.5 | `claude-sonnet-5-5` | 2 | 10 | Routine dev + orchestration; near-Opus on coding/agentic |
| Opus 5.5 | `claude-opus-5-5` | 4 | 20 | **Default** — agentic coding, hard debugging, multi-file features |
| Fable 5.2 | `claude-fable-5-2` | 8 | 40 | Only when correctness/complexity justify 2× Opus |

All 1M context. Prices checked 2026-11-18 — re-check against the `claude-api` skill, not here. Prior gen still served: `claude-opus-5` / `-4-8` / `-4-7` / `-4-6` ($5/$25, dearer than 5.5), `claude-sonnet-5` (same $2/$10), `claude-fable-5-1` / `claude-fable-5` ($10/$50, dearer than 5.2), `claude-sonnet-4-6` ($3/$15), `claude-haiku-4-5` ($1/$5, 200K, still takes `budget_tokens`).

**Effort** is the depth control: `output_config.effort` = `low|medium|high|xhigh|max` + adaptive thinking; `budget_tokens` is removed on the 5-series (sending it 400s). Default `high`, but **Opus 5.5 and Haiku 5.5 default `medium`**. Start `xhigh` for coding/agentic, `high` elsewhere, then sweep down — `low`/`medium` punch above their weight on Opus 5.x.

Gotchas (detail → `claude-api` skill):

- **Opus 5.5**: thinking can't be disabled · `max_tokens` caps thinking + text together — tight limits truncate · forced `tool_choice` 400s · thinking blocks tied to model + conversation · computer use needs `computer_toolset_20260801` · 512-token cache minimum, cache reads 0.05× · fast mode (`speed: "fast"`, $8/$40) on the Claude API, Managed Agents and Claude on Google Cloud (Anthropic-managed); Foundry uses a separate `claude-opus-5-5-fast` deployment instead.
- **Sonnet 5.5**: `thinking: {type:"disabled"}` 400s — send `{type:"between_tools"}` at `high` or below.
- **Haiku 5.5**: adaptive thinking on by default, `disabled` only at `high` or below · `budget_tokens` and non-default sampling 400 · no server-side refusal fallback · Haiku 4.5 code can break on migration.
- **Fable 5.2**: thinking always on · forced `tool_choice` 400s · `refusal` fallbacks · history-editing check on every account (harness must be append-only) · `computer_20251124` 400s except on Bedrock → `computer_toolset_20260801` · as executor, accepts only a `claude-fable-5-2` / `claude-mythos-5-2` advisor · start effort at `high`; `xhigh` only where a gain is measured.

**Context**: keep large refactors, multi-file features, and complex-interaction debugging out of the last 20% of the window; single-file edits, utilities, docs, and simple fixes don't care. Genuinely hard reasoning → Plan Mode + several critique rounds.

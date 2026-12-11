# Agent Orchestration

## Rungs — climb only as far as the work needs

Each rung costs context.

1. **Inline** — single-file edit / one grep-read-lookup → no agent, ever.
2. **Parallel** — 2+ independent read-only probes → one message. Overlapping writes → `isolation: "worktree"`.
3. **Graph** — 3+ tasks, real dependency edge, 2+ runnable at once → named `Agent` teammates + `SendMessage` → `team-driven-development`.
4. **Workflow** — real cycles (bounded refine, loop-until-dry) or fan-out at scale → `/gloop`.

**Rung 4 auth** — ultracode ON: standing; fire `/gloop`, state node count + round cap, don't ask. OFF (default, `xhigh`): propose + cost in one line. `/gloop` typed, "use a workflow" in the user's words, or a named workflow each *are* full authorization — never re-ask. Switch: `/effort ultracode|xhigh`.

Rung 3, or 4+ agents: state topology + node count + why, then proceed (don't wait). `/gloop --build` plans need `verify:` + `deps: [...]` per task; no verify = cannot loop, so `--build` skips rather than fake a cycle. Fan out *after* scaffolding and tests exist; greenfield has no verifiers, so per-node loops are theatre.

If the superpowers plugin is installed, after `superpowers:writing-plans` offer three: **Subagent-Driven** sequential · **Team-Driven** swarm · **Inline** batch w/ checkpoints.

## Mechanisms — three

`Agent` tool (rungs 1–3) — native, cheapest. `team-driven-development` — the only one with dependency-aware parallel + review gates. `Workflow` via `/gloop` — the only tier where a loop is code and therefore terminates.

**No goal-graph mechanism.** Work outliving one context uses `team-driven-development`'s `tasks.md` ledger, checked into the repo so a compact or restart resumes — durable state, **no** automatic back-edges, so routing a rejected verification is your job.

## Roster

`~/.claude/agents/`; each description is injected every session. Most specific match wins; unlisted → `general-purpose`. **Auto**: complex feature → planner · code just written → code-reviewer · bugfix/feature → tdd-guide · architectural decision → architect · build failure → build-error-resolver · frontend → `impeccable` + `design-taste-frontend` skills. Hard problems → split-role subagents (factual, senior engineer, security, consistency, redundancy). Mechanical work → downshift the model (`models.md`).

## Dispatch contract

A subagent has zero conversation context; a missing field gets resolved confidently wrong. Every prompt carries:

- **Goal** — outcome, not activity: "find why session cookie drops on refresh", not "look at auth".
- **Criteria** — when it's done: "every call site of `refreshToken`, with file:line", not "be thorough".
- **Return** — exact shape: "table: file:line · symbol · why it matters. No prose."
- **Loop** — bounded verify before reporting: run the check, paste real output; still red after one fix → report the failure verbatim, never "should work".

Prose loop instructions are unenforceable, so checkable work ends its prompt with:

```
End your response with exactly two lines:
VERIFY: <the single command that proves this worked>
EXIT: <that command's actual exit code>
Run it. Do not invent the code. If nothing is runnable, write VERIFY: none.
```

On receipt: no footer → unverified; re-check or re-dispatch, never fold it into your own "done" · `EXIT` ≠ 0 → the node failed, however confident the prose · `VERIFY: none` on runnable work (tests, build, script, HTTP call) → it dodged; re-dispatch naming the command · anything one command settles → run it yourself.

## Topologies

Pick by shape of work. **Fan-out** independent probes, need all → N agents, one message. **Pipeline** stages feed forward → no barrier between stages. **Judge panel** one answer, low confidence → N independent attempts, score, synthesize. **Loop-until-dry** unknown-size discovery (bug hunt, audit) → repeat until K empty rounds; dedupe against everything *seen*, not *accepted*. **Adversarial verify** → per finding, skeptics prompted to refute; kill on majority refute. **Bounded refine** → attempt, independent verify, re-enter with the failure appended, hard cap, honest fail.

The last three are **cycles** → `/gloop`; rungs 1–3 have no loop construct, so a hand-held round counter drifts. A cycle needs re-entry carrying the failure, a cap (never `while(true)`), and a verifier that didn't produce the work; anything less is a retry. Barrier only when stage N+1 needs cross-item context (dedupe, early-exit on zero, compare); otherwise it wastes the fast agents.

## Worktrees

For overlapping writes or a long background agent while the user works. Not for different-file edits or read-only research. Auto-cleans if unchanged; else merge or delete the returned path + branch promptly. Claude Code names them; never hand-create one. Quote paths passed between commands (some tools resolve to `\`). Huge repo: `git sparse-checkout set <dirs>` in the main tree *before* dispatch; worktrees inherit it, and it's the only lever.

## Anti-patterns

Silent caps ("checked top 10 of 40" reads as full coverage; say what was dropped) · trusting a confident report one command settles · spawning to look busy (one grep is a grep).

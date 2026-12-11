---
description: Run a bounded graph-with-loops workflow — generate → verify → fix, capped rounds, real cycles.
---

# /gloop — Graph With Loops

**Invoking this command is explicit authorization to call the `Workflow` tool.** That satisfies the tool's opt-in requirement ("the user invoked a slash command whose instructions tell you to call Workflow"). Call it. Do not ask again — the user granted it by typing `/gloop`.

Rung 4 of the dispatch ladder (`rules/common/agent-orchestration.md`). Exists because rungs 1–3 have **no loop construct**: back-edges there are hand-rolled and drift. Here the cycle is code, so it terminates.

## Usage

`/gloop <task>` — bounded refine loop (default)
`/gloop --dry <task>` — loop-until-dry discovery (bug hunt, audit)
`/gloop --build <plan>` — **graph of loops**: fan out over plan tasks, each node loops until its own verify passes
`/gloop --rounds N` — override cap (default 3, hard max 5)

## Required shape

Every `/gloop` workflow MUST have:

1. **A cycle** — re-enters a node with the previous failure appended. No cycle → this is rung 2/3 work, drop down, don't spend the tokens.
2. **A bound** — explicit max rounds. Never `while(true)`. Never rely on the model to feel done.
3. **A verifier separate from the producer** — the agent that made the thing does not grade it.
4. **An honest exit** — return `{ok:false, rounds, lastFailure}` at the cap. Never soften a capped-out loop into "mostly working".

## `--build` prerequisite: the plan must carry verify commands

A node can only loop if something can tell it that it failed. **A task with no verify command cannot loop** — it's a one-shot agent wearing a loop costume. So `--build` consumes a plan in this shape:

```
Task 4: rate limiter on /api/auth
  verify: pytest tests/test_ratelimit.py -q
  deps: [2]
```

`--build` **skips and reports** any task missing `verify:`. That is deliberate — silently running them as one-shots would fake the guarantee. If most tasks lack `verify:`, the plan isn't ready for a graph; scaffold and write tests first (see narrow-waist below).

**Narrow waist — where fan-out belongs:**

```
brainstorm → spec → plan          one mind
scaffold + interfaces + TESTS     one mind   ← creates the verifiers
═══ FAN OUT (--build) ═══         graph of loops
integrate + e2e                   one mind
```

Fan out *after* the verifiers exist. Greenfield with no tests is the worst case for per-node loops, not the best.

## Script — bounded refine loop (default)

```js
export const meta = {
  name: 'refine-loop',
  description: 'Bounded generate → verify → fix cycle',
  phases: [{ title: 'Attempt' }, { title: 'Verify' }],
}

const MAX = Math.min(args?.rounds ?? 3, 5)
const TASK = args?.task ?? 'see prompt'
const VERDICT = {
  type: 'object',
  properties: {
    exit: { type: 'integer' },
    command: { type: 'string' },
    output: { type: 'string' },
  },
  required: ['exit', 'command', 'output'],
}

let lastFailure = null

for (let round = 1; round <= MAX; round++) {
  const work = await agent(
    `${TASK}\n\n` +
    (lastFailure
      ? `Round ${round}. Your previous attempt FAILED verification:\n${lastFailure}\nFix the cause, not the symptom.`
      : `Round ${round}. First attempt.`) +
    `\n\nEnd with the single command that proves this works.`,
    { phase: 'Attempt', label: `attempt:${round}` }
  )

  const v = await agent(
    `Independently verify this work. You did NOT write it — try to prove it broken.\n\n${work}\n\n` +
    `Run the proving command yourself. Report its REAL exit code. Never invent one.`,
    { phase: 'Verify', label: `verify:${round}`, schema: VERDICT }
  )

  log(`round ${round}: exit=${v?.exit}`)
  if (v && v.exit === 0) return { ok: true, rounds: round, work, verified: v }
  lastFailure = v ? `${v.command} → exit ${v.exit}\n${v.output}` : 'verifier died'
}

return { ok: false, rounds: MAX, lastFailure }
```

## Script — graph of loops (`--build`)

```js
export const meta = {
  name: 'build-graph',
  description: 'Fan out over plan tasks; each node loops until its own verify passes',
  phases: [{ title: 'Build' }, { title: 'Integrate' }],
}

const MAX = Math.min(args?.rounds ?? 3, 5)
const VERDICT = {
  type: 'object',
  properties: {
    exit: { type: 'integer' },
    command: { type: 'string' },
    output: { type: 'string' },
  },
  required: ['exit', 'command', 'output'],
}

const all = args?.tasks ?? []
const tasks = all.filter(t => t && t.verify)
const unverifiable = all.filter(t => !t || !t.verify)
if (unverifiable.length) {
  log(`SKIPPED — no verify: ${unverifiable.map(t => t?.id ?? '?').join(', ')}`)
}

// An empty graph must NEVER fall through to integration: zero tasks means zero
// failures, so `failed.length` is 0 and "all N passed" is vacuously true with
// N=0 — a green light over an empty set. Caught in live fire when args arrived
// JSON-stringified and args.tasks was undefined.
if (!tasks.length) {
  log(`ABORT: no runnable tasks (${all.length} given, ${unverifiable.length} without verify:)`)
  return {
    ok: false,
    error: all.length ? 'no task had a verify: command' : 'no tasks received — check args is an OBJECT, not a JSON string',
    waves: 0, results: [], failed: [],
    skipped: unverifiable.map(t => t?.id),
  }
}

async function refine(task) {
  let lastFailure = null
  for (let r = 1; r <= MAX; r++) {
    const work = await agent(
      `${task.desc}\n\nRound ${r}.` +
      (lastFailure ? `\nPrevious attempt FAILED:\n${lastFailure}\nFix the cause, not the symptom.` : '') +
      `\n\nWhen you are done, \`${task.verify}\` must pass.`,
      { phase: 'Build', label: `${task.id}:build:${r}` }
    )
    const v = await agent(
      `You did NOT write this — try to prove it broken.\n` +
      `Run exactly: ${task.verify}\nReport the REAL exit code, never invent one.\n\n${work}`,
      { phase: 'Build', label: `${task.id}:verify:${r}`, schema: VERDICT }
    )
    if (v && v.exit === 0) return { id: task.id, ok: true, rounds: r, work }
    lastFailure = `${task.verify} → exit ${v?.exit}\n${v?.output ?? 'verifier died'}`
  }
  return { id: task.id, ok: false, rounds: MAX, lastFailure }
}

// dependency waves: a task runs only once every dep has SUCCEEDED
const done = new Map()
const results = []
let remaining = [...tasks]
let wave = 0

while (remaining.length && wave < 10) {
  wave++
  const ready = remaining.filter(t => (t.deps ?? []).every(d => done.get(d)?.ok))
  if (!ready.length) {
    log(`BLOCKED (failed or missing deps): ${remaining.map(t => t.id).join(', ')}`)
    remaining.forEach(t => results.push({ id: t.id, ok: false, blocked: true }))
    break
  }
  log(`wave ${wave}: ${ready.map(t => t.id).join(', ')}`)
  const waveOut = await parallel(ready.map(t => () => refine(t)))
  waveOut.filter(Boolean).forEach(r => { done.set(r.id, r); results.push(r) })
  remaining = remaining.filter(t => !done.has(t.id))
}

const failed = results.filter(r => !r.ok)
if (failed.length || !results.length) {   // !results.length: belt-and-braces vs vacuous success
  return { ok: false, waves: wave, results, failed: failed.map(r => r.id), skipped: unverifiable.map(t => t?.id) }
}

const integration = await agent(
  `All ${results.length} tasks passed their individual verifies. Now check they COMPOSE.\n` +
  `Look for interface drift, duplicated logic, and contradictory assumptions between modules.\n` +
  `Run the full suite. Report the REAL exit code.`,
  { phase: 'Integrate', label: 'integrate', schema: VERDICT }
)

return {
  ok: integration?.exit === 0,
  waves: wave,
  results,
  integration,
  skipped: unverifiable.map(t => t?.id),
}
```

## Script — loop-until-dry (`--dry`)

```js
export const meta = {
  name: 'loop-until-dry',
  description: 'Discovery loop: repeat until K rounds find nothing new',
  phases: [{ title: 'Find' }, { title: 'Judge' }],
}

const FINDINGS = {
  type: 'object',
  properties: {
    items: {
      type: 'array',
      items: {
        type: 'object',
        properties: { key: { type: 'string' }, file: { type: 'string' }, desc: { type: 'string' } },
        required: ['key', 'desc'],
      },
    },
  },
  required: ['items'],
}
const VERDICT = {
  type: 'object',
  properties: { real: { type: 'boolean' }, why: { type: 'string' } },
  required: ['real', 'why'],
}

const LENSES = ['correctness', 'edge cases', 'security']
const seen = new Set()
const confirmed = []
let dryRounds = 0
let round = 0

while (dryRounds < 2 && round < 4) {
  round++
  const found = await agent(
    `${args?.task}\n\nRound ${round}. Already reported (do NOT repeat): ` +
    (seen.size ? [...seen].join(', ') : '(nothing yet)'),
    { phase: 'Find', label: `find:${round}`, schema: FINDINGS }
  )

  const fresh = (found?.items ?? []).filter(i => !seen.has(i.key))
  if (!fresh.length) { dryRounds++; log(`round ${round}: dry (${dryRounds}/2)`); continue }

  dryRounds = 0
  fresh.forEach(i => seen.add(i.key))   // dedupe vs SEEN, not vs CONFIRMED — else rejects loop forever

  const judged = await parallel(fresh.map(item => () =>
    parallel(LENSES.map(lens => () =>
      agent(`Refute this via the ${lens} lens. Default to real=false if unsure.\n\n${item.desc}`,
        { phase: 'Judge', label: `judge:${item.key}:${lens}`, schema: VERDICT })
    )).then(votes => ({
      item,
      real: votes.filter(Boolean).filter(v => v.real).length >= 2,
    }))
  ))

  confirmed.push(...judged.filter(Boolean).filter(j => j.real).map(j => j.item))
  log(`round ${round}: +${fresh.length} fresh, ${confirmed.length} confirmed`)
}

return { confirmed, rounds: round, screened: seen.size }
```

## When the outer loop actually earns its cost

Measured, not assumed. Same task, same forced-failure setup, one variable changed:

| Builder can run the verifier? | Result |
|---|---|
| **Yes** (`wf_ca8b67d6-584`) | `rounds: 1`, back-edge never fired. The agent ran the test itself, saw the failures, fixed them **inside one turn**. The graph-level cycle was redundant. |
| **No** (`wf_a5b20a1e-bbf`) | `rounds: 2`, back-edge fired. Round 1 exit 1 → failure text crossed the edge → round 2 exit 0, and the round-2 agent reasoned explicitly from that output. |

**A capable builder with access to the verifier closes the loop internally.** So the graph-level back-edge only pays when:

1. The builder **cannot** run the verifier — CI-only suites, hardware, expensive integration runs, credentials the subagent lacks.
2. The **independent** verifier disagrees with the builder's self-check — the case that matters, since a builder grading its own work is the coin flip this design exists to remove.

If neither holds, the outer loop is paying 2 agents per round to re-derive what one agent would have done alone. Drop to rung 2/3.

Second-order effect worth keeping: a node whose only feedback is the failure text stays appropriately conservative. The round-2 agent refused to generalise its fix ("*those generalizations would also change inputs round 1 already got right — `3.13`, `a.b.c`, `1 + 2` — and I have no way to see which assertions currently pass*"). Verified: it left all three untouched. Blindness to the full suite produced *narrower*, safer edits — an argument for withholding the verifier even when you could grant it.

## Cost — say it before spending it

Multi-agent runs cost roughly **10–15× a single agent**. Before invoking:

- State node count and round cap in one line, then proceed. `/gloop` was the approval — don't re-ask.
- No cycle in the task → say so, drop to rung 2/3. Refusing to spend is right more often than not.
- Session workflow size guideline applies (currently: under 15 agents). `--build` worst case is `tasks × rounds × 2 + 1` agents — check it against the cap before launching.

## After the run

Report `ok`, `rounds`/`waves`, and the verifier's real exit code. On `ok:false` report `lastFailure` verbatim and name every `skipped` and `blocked` task. Never present a capped-out or partially-blocked run as success.

## Gotcha — `args` can arrive JSON-stringified

Observed live (`wf_d9cc1f7a-73f`): an object passed as `args` reached the script as a **string**, so `args.tasks` was `undefined`, zero tasks ran, and the graph reported a vacuous pass. **Prefer embedding the task list as a `const` in the script.** If you do use `args`, the empty-graph guard above will abort loudly rather than fake success — do not remove it.

Symptom to recognise: agent prompts containing `undefined` where an interpolated `args.*` value should be, and `waves: 0, results: []`.

## Regression test

`node ~/.claude/commands/gloop.test.mjs` — extracts the scripts from this file and executes their control flow against stubbed agents. Run it after editing any script above.

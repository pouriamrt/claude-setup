// Regression tests for the workflow scripts embedded in gloop.md.
// Extracts each ```js block, strips its `export const meta`, and EXECUTES the
// remaining body as the async function the Workflow runtime actually runs —
// with agent()/parallel()/log() stubbed. Catches control-flow bugs (missing
// caps, bad dedupe, dep-ordering errors) that a syntax check cannot.
//
// Run: node ~/.claude/commands/gloop.test.mjs

import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { dirname, join } from 'node:path'

const HERE = dirname(fileURLToPath(import.meta.url))
// normalise CRLF: on Windows an editor can rewrite gloop.md with \r\n and the
// fence regex would silently match nothing
const SRC = readFileSync(join(HERE, '..', 'commands', 'gloop.md'), 'utf8').replace(/\r\n/g, '\n')
const AsyncFunction = Object.getPrototypeOf(async function () {}).constructor

const blocks = [...SRC.matchAll(/```js\n([\s\S]*?)```/g)].map(m => m[1])
const byName = {}
for (const b of blocks) {
  const name = b.match(/name:\s*'([^']+)'/)?.[1]
  if (name) byName[name] = b.replace(/export const meta = \{[\s\S]*?\n\}\n/, '')
}

// real parallel(): never rejects, failures become null (matches documented contract)
const parallel = thunks =>
  Promise.all(thunks.map(t => Promise.resolve().then(t).catch(() => null)))

async function run(name, { agent, args = {}, log = () => {} }) {
  const body = byName[name]
  if (!body) throw new Error(`script "${name}" not found in gloop.md`)
  const fn = new AsyncFunction('agent', 'parallel', 'log', 'phase', 'args', 'budget', body)
  return fn(agent, parallel, log, () => {}, args,
    { total: null, spent: () => 0, remaining: () => Infinity })
}

let pass = 0, fail = 0
const results = []
async function test(name, fn) {
  try { await fn(); pass++; results.push(`  PASS  ${name}`) }
  catch (e) { fail++; results.push(`  FAIL  ${name}\n          ${e.message}`) }
}
const eq = (a, b, m) => {
  const A = JSON.stringify(a), B = JSON.stringify(b)
  if (A !== B) throw new Error(`${m}\n          expected ${B}\n          got      ${A}`)
}
const ok = (c, m) => { if (!c) throw new Error(m) }

// ---------------------------------------------------------------- refine-loop

await test('refine: caps at MAX rounds and fails honestly', async () => {
  let attempts = 0
  const r = await run('refine-loop', {
    args: { task: 't', rounds: 3 },
    agent: async (p, o) => {
      if (o.phase === 'Attempt') { attempts++; return 'work' }
      return { exit: 1, command: 'pytest', output: 'boom' }
    },
  })
  eq(attempts, 3, 'should attempt exactly MAX times')
  eq(r.ok, false, 'must not claim success at cap')
  ok(r.lastFailure?.includes('boom'), 'lastFailure must carry real verifier output')
})

await test('refine: exits early when verify passes', async () => {
  let attempts = 0
  const r = await run('refine-loop', {
    args: { task: 't', rounds: 5 },
    agent: async (p, o) => {
      if (o.phase === 'Attempt') { attempts++; return 'work' }
      return { exit: attempts >= 2 ? 0 : 1, command: 'c', output: '' }
    },
  })
  eq(r.ok, true, 'should succeed')
  eq(r.rounds, 2, 'should stop on first green round')
  eq(attempts, 2, 'must not keep attempting after success')
})

await test('refine: feeds previous failure into the next round', async () => {
  const prompts = []
  await run('refine-loop', {
    args: { task: 't', rounds: 2 },
    agent: async (p, o) => {
      if (o.phase === 'Attempt') { prompts.push(p); return 'w' }
      return { exit: 1, command: 'cmd', output: 'ERR-XYZ' }
    },
  })
  ok(!prompts[0].includes('ERR-XYZ'), 'round 1 must not reference a failure')
  ok(prompts[1].includes('ERR-XYZ'), 'round 2 must carry the round-1 failure (this is the back-edge)')
})

await test('refine: hard-caps rounds at 5 even if asked for more', async () => {
  let attempts = 0
  await run('refine-loop', {
    args: { task: 't', rounds: 99 },
    agent: async (p, o) => {
      if (o.phase === 'Attempt') { attempts++; return 'w' }
      return { exit: 1, command: 'c', output: '' }
    },
  })
  eq(attempts, 5, 'rounds must clamp to 5')
})

await test('refine: survives a dead verifier without crashing', async () => {
  const r = await run('refine-loop', {
    args: { task: 't', rounds: 2 },
    agent: async (p, o) => (o.phase === 'Attempt' ? 'w' : null),
  })
  eq(r.ok, false, 'null verdict must not read as success')
  ok(r.lastFailure?.includes('verifier died'), 'should record verifier death')
})

// ---------------------------------------------------------------- build-graph

const T = (id, deps = []) => ({ id, desc: `do ${id}`, verify: `test-${id}`, deps })

await test('build: skips tasks with no verify command', async () => {
  const logs = []
  const r = await run('build-graph', {
    args: { tasks: [T('a'), { id: 'b', desc: 'no verify' }] },
    log: m => logs.push(m),
    agent: async (p, o) =>
      o.label?.includes(':verify:') || o.label === 'integrate'
        ? { exit: 0, command: 'c', output: '' } : 'w',
  })
  eq(r.skipped, ['b'], 'unverifiable task must be reported as skipped')
  ok(logs.some(l => l.includes('SKIPPED')), 'must log the skip, not swallow it')
  eq(r.results.length, 1, 'only the verifiable task should run')
})

await test('build: respects dependency order across waves', async () => {
  const order = []
  const r = await run('build-graph', {
    args: { tasks: [T('c', ['a']), T('a'), T('b', ['a'])] },
    agent: async (p, o) => {
      if (o.label?.includes(':build:')) { order.push(o.label.split(':')[0]); return 'w' }
      return { exit: 0, command: 'c', output: '' }
    },
  })
  eq(order[0], 'a', 'dep must build first')
  ok(order.indexOf('a') < order.indexOf('b'), 'b waits for a')
  ok(order.indexOf('a') < order.indexOf('c'), 'c waits for a')
  eq(r.waves, 2, 'should resolve in exactly 2 waves')
  eq(r.ok, true, 'all green + integration green')
})

await test('build: dependents are BLOCKED when their dep fails', async () => {
  const logs = []
  const r = await run('build-graph', {
    args: { tasks: [T('a'), T('b', ['a'])], rounds: 2 },
    log: m => logs.push(m),
    agent: async (p, o) => {
      if (o.label?.includes(':build:')) return 'w'
      return { exit: o.label?.startsWith('a:') ? 1 : 0, command: 'c', output: 'fail' }
    },
  })
  eq(r.ok, false, 'must not report success when a task failed')
  ok(r.failed.includes('a'), 'a must be listed failed')
  ok(r.results.find(x => x.id === 'b')?.blocked, 'b must be marked blocked, not silently dropped')
  ok(logs.some(l => l.includes('BLOCKED')), 'must log the block')
})

await test('build: never runs integration while a task is failing', async () => {
  let integrated = false
  await run('build-graph', {
    args: { tasks: [T('a')], rounds: 2 },
    agent: async (p, o) => {
      if (o.label === 'integrate') { integrated = true; return { exit: 0, command: 'c', output: '' } }
      if (o.label?.includes(':build:')) return 'w'
      return { exit: 1, command: 'c', output: 'no' }
    },
  })
  eq(integrated, false, 'integration must not run over a failed graph')
})

// Regression: LIVE-FIRE bug wf_d9cc1f7a-73f. args arrived JSON-stringified, so
// args.tasks was undefined -> zero tasks -> zero failures -> the script told the
// integrator "All 0 tasks passed their individual verifies" and ran it over an
// empty set. Only the integrator's honesty kept ok from being true.
await test('build: an EMPTY task list fails loudly and never integrates', async () => {
  let integrated = false
  const logs = []
  const r = await run('build-graph', {
    args: { tasks: [] },
    log: m => logs.push(m),
    agent: async (p, o) => {
      if (o.label === 'integrate') { integrated = true; return { exit: 0, command: 'c', output: '' } }
      return 'w'
    },
  })
  eq(integrated, false, 'must NOT integrate over an empty graph')
  eq(r.ok, false, 'zero tasks is not success')
  eq(r.waves, 0, 'no waves should run')
  ok(r.error?.includes('no tasks'), 'must name the cause, incl. the args-as-string trap')
  ok(logs.some(l => l.includes('ABORT')), 'must log the abort')
})

await test('build: tasks that ALL lack verify: is a failure, not a pass', async () => {
  let integrated = false
  const r = await run('build-graph', {
    args: { tasks: [{ id: 'a', desc: 'x' }, { id: 'b', desc: 'y' }] },
    agent: async (p, o) => {
      if (o.label === 'integrate') { integrated = true; return { exit: 0, command: 'c', output: '' } }
      return 'w'
    },
  })
  eq(integrated, false, 'nothing verifiable ran — integration is meaningless')
  eq(r.ok, false, 'must not report success')
  eq(r.skipped, ['a', 'b'], 'both must be reported skipped')
  ok(r.error?.includes('verify'), 'error must point at the missing verify: commands')
})

await test('build: total agent death exhausts waves without faking success', async () => {
  // every refine() dies -> parallel() nulls them -> done never fills -> the wave
  // loop spins to its cap with results still []. Without the !results.length
  // gate this reaches integration as "all 0 passed".
  let integrated = false
  const r = await run('build-graph', {
    args: { tasks: [T('a'), T('b')] },
    agent: async (p, o) => {
      if (o.label === 'integrate') { integrated = true; return { exit: 0, command: 'c', output: '' } }
      throw new Error('agent died')
    },
  })
  eq(integrated, false, 'must not integrate when every node died')
  eq(r.ok, false, 'total death is not success')
})

await test('build: a red integration flips ok to false', async () => {
  const r = await run('build-graph', {
    args: { tasks: [T('a')] },
    agent: async (p, o) => {
      if (o.label === 'integrate') return { exit: 1, command: 'suite', output: 'drift' }
      if (o.label?.includes(':build:')) return 'w'
      return { exit: 0, command: 'c', output: '' }
    },
  })
  eq(r.ok, false, 'nodes green + integration red must still be a failure')
})

await test('build: terminates on a dependency cycle', async () => {
  const r = await run('build-graph', {
    args: { tasks: [T('a', ['b']), T('b', ['a'])] },
    agent: async () => 'w',
  })
  eq(r.ok, false, 'cycle must fail, not hang')
  ok(r.results.every(x => x.blocked), 'both nodes blocked')
})

// ------------------------------------------------------------ loop-until-dry

await test('dry: stops after 2 consecutive empty rounds', async () => {
  let finds = 0
  const r = await run('loop-until-dry', {
    args: { task: 'hunt' },
    agent: async (p, o) => {
      if (o.phase === 'Find') {
        finds++
        return { items: finds === 1 ? [{ key: 'k1', desc: 'd1' }] : [] }
      }
      return { real: true, why: 'y' }
    },
  })
  eq(finds, 3, 'one productive round + two dry rounds')
  eq(r.rounds, 3, 'round count must match')
})

await test('dry: dedupes against SEEN so rejects cannot loop forever', async () => {
  let finds = 0
  const r = await run('loop-until-dry', {
    args: { task: 'hunt' },
    agent: async (p, o) => {
      if (o.phase === 'Find') { finds++; return { items: [{ key: 'same', desc: 'd' }] } }
      return { real: false, why: 'not real' }   // always rejected
    },
  })
  eq(r.confirmed.length, 0, 'nothing should be confirmed')
  eq(r.screened, 1, 'the repeated finding must be screened exactly once')
  // MUST terminate via dry-detection (1 productive + 2 dry = 3), NOT by falling
  // out of the round<4 safety cap. Asserting only "finds <= 4" lets a broken
  // dedupe pass, because the hard cap stops it either way.
  eq(r.rounds, 3, 'must converge by going dry, not by hitting the round cap')
  eq(finds, 3, 'a re-reported finding must not count as fresh')
})

await test('dry: tells the finder what was already reported', async () => {
  const prompts = []
  let n = 0
  await run('loop-until-dry', {
    args: { task: 'hunt' },
    agent: async (p, o) => {
      if (o.phase === 'Find') { prompts.push(p); return { items: n++ === 0 ? [{ key: 'dup-key', desc: 'd' }] : [] } }
      return { real: true, why: '' }
    },
  })
  ok(prompts[0].includes('nothing yet'), 'round 1 has no prior findings')
  ok(prompts[1].includes('dup-key'), 'later rounds must carry the seen-list so the finder can skip it')
})

await test('dry: a productive round RESETS the consecutive-dry counter', async () => {
  // dry -> productive -> dry ... is the only shape where "K consecutive" differs
  // from "K total". Without the reset the run quits a round early and drops work.
  let n = 0
  const r = await run('loop-until-dry', {
    args: { task: 'hunt' },
    agent: async (p, o) => {
      if (o.phase === 'Find') {
        n++
        return { items: n === 2 ? [{ key: 'late', desc: 'found on the rebound' }] : [] }
      }
      return { real: true, why: '' }
    },
  })
  eq(r.rounds, 4, 'dry(1) -> productive(reset) -> dry(1) -> dry(2): must run all 4, not stop at 3')
  eq(r.confirmed.map(c => c.key), ['late'], 'the late finding must survive')
})

await test('dry: majority refute kills a finding, 2-of-3 keeps it', async () => {
  let n = 0
  const r = await run('loop-until-dry', {
    args: { task: 'hunt' },
    agent: async (p, o) => {
      if (o.phase === 'Find') return { items: n++ === 0 ? [{ key: 'a', desc: 'a' }, { key: 'b', desc: 'b' }] : [] }
      if (o.label.includes(':a:')) return { real: o.label.endsWith('security'), why: '' }  // 1/3 → dies
      return { real: !o.label.endsWith('security'), why: '' }                              // 2/3 → lives
    },
  })
  eq(r.confirmed.map(c => c.key), ['b'], 'only the 2-of-3 finding survives')
})

await test('dry: a dead judge does not crash the run', async () => {
  let n = 0
  const r = await run('loop-until-dry', {
    args: { task: 'hunt' },
    agent: async (p, o) => {
      if (o.phase === 'Find') return { items: n++ === 0 ? [{ key: 'a', desc: 'a' }] : [] }
      throw new Error('judge exploded')
    },
  })
  eq(r.confirmed.length, 0, 'dead judges must not confirm anything')
})

console.log(`\ngloop.md script regression\n${results.join('\n')}`)
console.log(`\n  ${pass} passed, ${fail} failed\n`)
process.exit(fail ? 1 : 0)

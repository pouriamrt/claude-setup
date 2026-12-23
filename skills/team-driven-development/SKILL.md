---
name: team-driven-development
description: Use when executing implementation plans with 3+ tasks that have a dependency structure allowing parallel work. Escalates from subagent-driven-development by using named Agent teammates with dependency-aware task-file coordination, hybrid review strategy, and worktree isolation.
---

# Team-Driven Development

Execute plans by spawning named `Agent` teammates (the session has one implicit team) with dependency-aware parallel execution, coordinated via a lead-owned task file (`tasks.md`) and `SendMessage`. Uses a hybrid review strategy: inline review for critical-path tasks (those with dependents), batch review for leaf tasks.

**Why teams over subagents:** Subagent-driven-development executes tasks sequentially (one at a time). When the plan has 3+ tasks with a parallelizable dependency graph, a team swarm can execute independent tasks concurrently while respecting dependencies. The team lead orchestrates, implementers work in parallel, and reviewers gate quality before downstream tasks begin.

**Core principle:** Dependency graph drives everything. Parallelism, review timing, worktree isolation, and model selection all derive from the task DAG.

## When to Use

```dot
digraph when_to_use {
    "Have implementation plan?" [shape=diamond];
    "3+ tasks?" [shape=diamond];
    "Tasks have dependency structure?" [shape=diamond];
    "2+ tasks can run in parallel?" [shape=diamond];
    "team-driven-development" [shape=box style=filled fillcolor=lightblue];
    "subagent-driven-development" [shape=box];
    "dispatching-parallel-agents" [shape=box];
    "Manual or brainstorm first" [shape=box];

    "Have implementation plan?" -> "3+ tasks?" [label="yes"];
    "Have implementation plan?" -> "Manual or brainstorm first" [label="no"];
    "3+ tasks?" -> "Tasks have dependency structure?" [label="yes"];
    "3+ tasks?" -> "subagent-driven-development" [label="no - use sequential"];
    "Tasks have dependency structure?" -> "2+ tasks can run in parallel?" [label="yes"];
    "Tasks have dependency structure?" -> "dispatching-parallel-agents" [label="no - fully independent"];
    "2+ tasks can run in parallel?" -> "team-driven-development" [label="yes"];
    "2+ tasks can run in parallel?" -> "subagent-driven-development" [label="no - purely sequential chain"];
}
```

### Decision Matrix

| Signal | Use Team | Use Subagent | Use Parallel Agents |
|--------|----------|-------------|-------------------|
| Tasks: 2 sequential | No | **Yes** | No |
| Tasks: 5 independent | No | No | **Yes** |
| Tasks: 8 with dependency DAG | **Yes** | No | No |
| Foundation task blocks 4+ workers | **Yes** | No | No |
| All tasks touch same file | No | **Yes** | No |
| Tasks split by domain, no deps | No | No | **Yes** |
| Mixed: some deps, some independent | **Yes** | No | No |

**Rule of thumb:** If you can draw a dependency graph where at least 2 tasks can start simultaneously, use team-driven-development.

## The Process

```dot
digraph process {
    rankdir=TB;
    node [fontsize=10];

    "1. Read plan, build dependency graph" [shape=box];
    "2. Classify tasks: critical-path vs leaf" [shape=box];
    "3. Assign review strategy per task" [shape=box];
    "4. Determine file overlap, assign worktrees" [shape=box];
    "5. Select models per role" [shape=box];
    "6. Spawn named Agent teammates" [shape=box];
    "7. Write tasks.md with dependencies" [shape=box];
    "8. Dispatch team members" [shape=box];

    subgraph cluster_execution {
        label="Execution (managed by team lead)";
        "Lead dispatches ready tasks via SendMessage" [shape=box];
        "Implementer completes task" [shape=box];
        "Critical-path? Inline review" [shape=diamond];
        "Dispatch reviewer immediately" [shape=box];
        "Reviewer approves?" [shape=diamond];
        "Implementer fixes, re-review" [shape=box];
        "Mark task complete, unblock dependents" [shape=box];
        "Queue for batch review" [shape=box];
        "More tasks?" [shape=diamond];
    }

    "Batch review phase: review all leaf tasks" [shape=box];
    "Integration check: full test suite" [shape=box];
    "Use superpowers:finishing-a-development-branch" [shape=box style=filled fillcolor=lightgreen];

    "1. Read plan, build dependency graph" -> "2. Classify tasks: critical-path vs leaf";
    "2. Classify tasks: critical-path vs leaf" -> "3. Assign review strategy per task";
    "3. Assign review strategy per task" -> "4. Determine file overlap, assign worktrees";
    "4. Determine file overlap, assign worktrees" -> "5. Select models per role";
    "5. Select models per role" -> "6. Spawn named Agent teammates";
    "6. Spawn named Agent teammates" -> "7. Write tasks.md with dependencies";
    "7. Write tasks.md with dependencies" -> "8. Dispatch team members";
    "8. Dispatch team members" -> "Lead dispatches ready tasks via SendMessage";
    "Lead dispatches ready tasks via SendMessage" -> "Implementer completes task";
    "Implementer completes task" -> "Critical-path? Inline review";
    "Critical-path? Inline review" -> "Dispatch reviewer immediately" [label="yes"];
    "Critical-path? Inline review" -> "Queue for batch review" [label="no - leaf"];
    "Dispatch reviewer immediately" -> "Reviewer approves?";
    "Reviewer approves?" -> "Mark task complete, unblock dependents" [label="yes"];
    "Reviewer approves?" -> "Implementer fixes, re-review" [label="no"];
    "Implementer fixes, re-review" -> "Reviewer approves?";
    "Mark task complete, unblock dependents" -> "More tasks?";
    "Queue for batch review" -> "More tasks?";
    "More tasks?" -> "Lead dispatches ready tasks via SendMessage" [label="yes"];
    "More tasks?" -> "Batch review phase: review all leaf tasks" [label="no"];
    "Batch review phase: review all leaf tasks" -> "Integration check: full test suite";
    "Integration check: full test suite" -> "Use superpowers:finishing-a-development-branch";
}
```

## Step 1: Build the Dependency Graph

Read the plan and extract:

1. **All tasks** with their full text (paste into `tasks.md` entries and dispatch messages, never make agents read the plan file)
2. **Dependencies** between tasks (task B needs output of task A)
3. **File ownership** per task (which files each task creates or modifies)

### Dependency analysis checklist

- [ ] Does task B import/use types defined in task A? (dependency)
- [ ] Does task B extend/modify code created by task A? (dependency)
- [ ] Do tasks A and B both create independent modules with no shared interface? (parallel)
- [ ] Does a "foundation" task create shared utilities used by 3+ other tasks? (fan-out dependency)
- [ ] Are there circular dependencies? (break them by extracting shared interface into a new task)

### Example graph

```
Plan: "Add user auth system"
  Task 1: Create auth types and interfaces        (foundation)
  Task 2: Implement JWT token service              (depends on 1)
  Task 3: Implement session storage                (depends on 1)
  Task 4: Build login endpoint                     (depends on 2, 3)
  Task 5: Build registration endpoint              (depends on 2, 3)
  Task 6: Add auth middleware                      (depends on 2)
  Task 7: Write integration tests                  (depends on 4, 5, 6)

Graph:
  1 → 2 → 4 → 7
  1 → 3 → 5 → 7
  1 → 2 → 6 → 7

Parallel opportunities:
  - Tasks 2, 3 can run in parallel (both depend only on 1)
  - Tasks 4, 5, 6 can run in parallel (once their deps complete)
```

## Step 2: Classify Tasks

Every task falls into one of two categories based on the dependency graph:

**Critical-path tasks** (have dependents):
- Other tasks are blocked waiting on this task's output
- Errors here cascade downstream
- Get **inline review** before being marked complete
- Example: Task 1 (foundation), Task 2 (JWT service used by 3 downstream tasks)

**Leaf tasks** (no dependents):
- No other task depends on this task's output
- Errors here are contained
- Get **batch review** after all implementation finishes
- Example: Task 7 (integration tests), or any terminal task in the DAG

**Classification rule:** If `task.blockedBy` is non-empty for any other task referencing this task, it's critical-path. Otherwise it's a leaf.

## Step 3: Hybrid Review Strategy

This is the core differentiator from subagent-driven-development.

### Inline review (critical-path tasks)

When an implementer completes a critical-path task:

1. Team lead dispatches a reviewer agent immediately (use `./team-reviewer-prompt.md`)
2. Reviewer does **spec compliance + code quality** in a single pass (combined review, not two-stage, for speed)
3. If issues found: team lead sends fix instructions back to the implementer via SendMessage
4. Implementer fixes, reviewer re-reviews
5. Only after review passes does team lead mark the task complete (unblocking dependents)

**Why combined review for inline:** Two-stage review (spec then quality) adds a round trip. For critical-path tasks, speed matters because dependents are waiting. A single reviewer checking both spec compliance and code quality in one pass is faster with acceptable quality.

### Batch review (leaf tasks)

When all implementation is done:

1. Team lead dispatches reviewer agents in parallel (one per leaf task, or grouped by domain)
2. Reviewers do full two-stage review (spec compliance, then code quality) since there's no urgency
3. If issues found: team lead dispatches fix agents with specific instructions
4. Re-review, at most 3 rounds per task; still not approved → stop and escalate to the user with the open findings

**Why two-stage for batch:** No time pressure (nothing is blocked), so the thoroughness of two-stage review is worth it.

### Review strategy summary

| Task type | Review timing | Review depth | Reason |
|-----------|--------------|-------------|--------|
| Critical-path | Inline (immediate) | Combined single-pass | Speed: dependents are waiting |
| Leaf | Batch (after all impl) | Two-stage (spec then quality) | Thoroughness: no time pressure |

## Step 4: File Overlap and Worktree Isolation

Analyze file ownership from Step 1:

**No overlap** (tasks touch different files): Run in main tree, no worktrees needed.

**Overlap detected** (2+ tasks modify the same file): Use `isolation: "worktree"` for the overlapping agents.

**Common pattern:** Foundation task creates files, downstream tasks modify them. This is not overlap since dependencies ensure sequential access. Only flag true parallel overlap.

```
# Overlap detection pseudocode
for each pair of tasks that CAN run in parallel:
    if task_A.files ∩ task_B.files is non-empty:
        mark both for worktree isolation
```

**Worktree merge order:** When worktree agents complete, merge in dependency order (foundation first, leaves last) to minimize conflicts.

## Step 5: Model Selection

| Role | Model tier | Rationale |
|------|-----------|-----------|
| Team lead (orchestrator) | Most capable (opus) | Coordination, judgment, dependency management |
| Implementer (foundation/critical) | Most capable (opus) | Multi-file, integration concerns |
| Implementer (leaf/mechanical) | Fast (haiku) | Isolated, clear spec, 1-2 files |
| Reviewer (inline) | Standard (sonnet) | Judgment on spec + quality combined |
| Reviewer (batch) | Standard (sonnet) | Thorough two-stage review |
| Integrator | Most capable (opus) | Cross-cutting verification |

**Override signals:**
- Task touches 5+ files or requires design judgment: bump implementer to standard/capable
- Task is pure boilerplate with complete spec: drop to fast model
- Review of architectural code: bump reviewer to most capable

## Step 6: Create the Team

Spawn teammates via the `Agent` tool, giving each a `name` so `SendMessage` can address them (the session has one implicit team). Launch independent teammates in a single message so they run concurrently.

### Team composition

```
Team: "{feature-name}-dev"
  team-lead        (orchestrator, opus)
  impl-1..N        (implementers, model per Step 5)
  reviewer-1..M    (reviewers, sonnet)
  integrator       (final verification, opus)
```

**How many implementers?** Match the maximum parallelism in the dependency graph. If at most 3 tasks can run simultaneously, create 3 implementers. Don't over-provision (idle agents waste resources).

**How many reviewers?** For inline review: 1 reviewer is usually sufficient (critical-path tasks complete one at a time per dependency chain). For batch review: dispatch parallel reviewers matching the number of leaf tasks. Reviewers can be created on-demand rather than pre-provisioned.

### Team lead prompt

Use `./team-lead-prompt.md` template. The team lead:
- Maintains `tasks.md` (lead-owned working file, scratchpad or gitignored) with all tasks and dependencies (from Step 1)
- Assigns tasks to implementers as they become unblocked
- Monitors for BLOCKED/NEEDS_CONTEXT status and intervenes
- Dispatches inline reviewers for critical-path tasks
- Orchestrates batch review phase after all implementation
- Dispatches integrator for final verification
- Uses `superpowers:finishing-a-development-branch` at the end

### Implementer prompts

Use `./team-implementer-prompt.md` template. Each implementer:
- Receives full task text + context in the dispatch `SendMessage` (push model — no polling)
- Implements, tests, commits, self-reviews
- Reports status back to the lead via `SendMessage`: DONE | DONE_WITH_CONCERNS | NEEDS_CONTEXT | BLOCKED

### Reviewer prompts

Use `./team-reviewer-prompt.md` template. Each reviewer:
- For inline mode: combined spec + quality review in one pass
- For batch mode: two-stage review (spec compliance first, then code quality)
- Reports: APPROVED | ISSUES_FOUND (with specific file:line references)

### Integrator prompt

Use `./team-integrator-prompt.md` template. The integrator:
- Runs full test suite
- Checks for cross-task conflicts (import errors, type mismatches)
- Verifies all tasks collectively satisfy the plan's goals
- Reports: PASS | FAIL (with specific failures)

## Step 7: Write tasks.md with Dependencies

The lead writes all tasks upfront to `tasks.md` (there is no shared TaskList tool — the lead owns this file and is the single writer):

```markdown
## Task 1: Create auth types
status: pending | in-progress | done | blocked
blockedBy: —
owner: —
review: inline | batch
worktree: false
files: src/auth/types.ts, src/auth/interfaces.ts
> [full task text from plan]

## Task 2: JWT token service
status: pending
blockedBy: 1
...
```

Implementers never read or write this file — they get task text via `SendMessage` and report status the same way; the lead updates `tasks.md` on each report.

## Step 8: Dispatch and Monitor

1. **Dispatch team lead** with the full plan context and dependency graph summary
2. **Team lead dispatches implementers** for all initially-unblocked tasks (those with no blockedBy)
3. **As tasks complete**, team lead checks what's unblocked and dispatches next wave
4. **Critical-path completions** trigger inline review before unblocking
5. **After all implementation**, team lead triggers batch review for leaf tasks
6. **After all reviews pass**, team lead dispatches integrator
7. **After integration passes**, team lead invokes `superpowers:finishing-a-development-branch`

### Monitoring pattern (team lead)

```
loop:
  process incoming SendMessage reports → update tasks.md
  for each task reported DONE or DONE_WITH_CONCERNS:
    if critical-path:
      dispatch reviewer (inline)
      wait for APPROVED before marking complete
    if leaf:
      note for batch review
    if DONE, mark complete → check newly-unblocked tasks → dispatch
  for each task marked BLOCKED or NEEDS_CONTEXT:
    read agent's message
    provide context or re-assign with more capable model
  if all implementation tasks complete:
    enter batch review phase
  if all reviews approved:
    dispatch integrator
```

## Example Walkthrough

```
Plan: "Add user auth system" (7 tasks, graph from Step 1)

You: I'm using Team-Driven Development to execute this plan.

[Step 1: Build dependency graph]
  Task 1 (foundation) → Tasks 2, 3 (parallel) → Tasks 4, 5, 6 (parallel) → Task 7

[Step 2: Classify]
  Critical-path: Tasks 1, 2, 3, 4, 5, 6 (all have dependents or are on path to 7)
  Leaf: Task 7 (integration tests, nothing depends on it)

[Step 3: Review strategy]
  Tasks 1-6: inline review (combined single-pass)
  Task 7: batch review (two-stage)

[Step 4: File overlap]
  Tasks 2 and 3 run in parallel, touch different files → no worktree needed
  Tasks 4, 5, 6 run in parallel, task 4 and 6 both touch middleware.ts → worktree for task 6

[Step 5: Models]
  Team lead: opus | Task 1 impl: opus | Tasks 2,3: sonnet | Tasks 4,5,6: sonnet | Task 7: haiku
  Reviewers: sonnet | Integrator: opus

[Step 6: Create team "{auth}-dev" with 3 implementers, 1 reviewer, 1 integrator]

[Step 7: tasks.md with all 7 tasks and dependencies]

[Step 8: Dispatch]
  Wave 1: Task 1 (only unblocked task)
    impl-1 implements → reviewer approves → task 1 complete

  Wave 2: Tasks 2, 3 (now unblocked)
    impl-1 takes task 2, impl-2 takes task 3 (parallel)
    Both complete → inline review for each → both approved → tasks 2, 3 complete

  Wave 3: Tasks 4, 5, 6 (now unblocked)
    impl-1 takes task 4, impl-2 takes task 5, impl-3 takes task 6 (parallel)
    Task 6 in worktree (overlaps with task 4)
    All complete → inline review → all approved → merge worktree for task 6

  Wave 4: Task 7 (now unblocked)
    impl-1 takes task 7
    Complete → queued for batch review (leaf task)

  Batch review: reviewer does two-stage review of task 7
  Integration: integrator runs full suite, verifies cross-task integration
  Done → superpowers:finishing-a-development-branch
```

## Handling Failures

### Implementer reports BLOCKED

1. Team lead reads the blocker description
2. If context problem: provide context via SendMessage and let implementer continue
3. If task too hard: re-dispatch with more capable model
4. If task too large: break into subtasks, add to tasks.md with dependencies
5. If plan is wrong: escalate to user

### Implementer reports NEEDS_CONTEXT

1. Team lead checks if the needed context exists in the plan or codebase
2. If available: send via SendMessage
3. If not available: escalate to user

### Reviewer finds issues

1. For inline: team lead sends fix instructions to implementer, implementer fixes, re-review
2. For batch: team lead dispatches fix agent (fresh, with specific instructions), then re-review
3. Never skip re-review after fixes
4. After 3 rounds without approval, stop and escalate to the user with the open findings

### Integrator reports FAIL

1. Read failure details
2. If test failure: dispatch fix agent targeting the specific test/code
3. If cross-task conflict: identify which tasks conflict, dispatch fix agent with both contexts
4. If architectural issue: escalate to user
5. Re-run integration after fixes

### Agent becomes unresponsive

1. Check tasks.md / the agent's last SendMessage report
2. If no update for extended period: assume stuck, create a new agent for the task
3. Don't wait indefinitely; set a mental timeout based on task complexity

## Cost and Speed Analysis

**vs. subagent-driven-development:**
- Faster for plans with parallelism (N tasks in time of longest chain, not sum of all)
- More agents running simultaneously (higher concurrent cost, but lower total tokens due to parallelism)
- Inline review adds one reviewer per critical-path task completion (vs two sequential reviewers in subagent-driven)
- Batch review at end is parallelized (vs sequential per-task in subagent-driven)

**vs. dispatching-parallel-agents:**
- More overhead (teammate spawning, tasks.md management, team lead coordination)
- But handles dependencies (parallel agents assume full independence)
- Quality gates built in (parallel agents have no review step)

**Break-even point:** Team-driven-development pays off when:
- 4+ tasks with at least 2 waves of parallelism
- Total plan duration with teams < total plan duration sequential
- Quality matters (review gates prevent rework)

## Red Flags

**Never:**
- Start implementation on main/master without explicit user consent
- Skip inline review for critical-path tasks (dependents build on unreviewed code)
- Over-provision implementers (idle agents waste context and cost)
- Let team lead implement tasks itself (it coordinates, doesn't build)
- Dispatch tasks before their dependencies are marked complete
- Ignore BLOCKED status (something must change before retry)
- Skip integration check (parallel work can conflict in subtle ways)
- Use worktree isolation for non-overlapping tasks (overhead without benefit)
- Merge worktrees out of dependency order (causes conflict cascades)

**If in doubt:**
- Fewer implementers > more implementers (easier to coordinate)
- Inline review > skip review (catching issues early saves rework)
- Escalate to user > guess (wrong assumptions cascade through the team)

## Integration

**Required workflow skills:**
- **superpowers:using-git-worktrees** - Only when Step 4 finds overlapping files
- **superpowers:writing-plans** - Creates the plan this skill executes
- **superpowers:finishing-a-development-branch** - Complete development after all tasks

**Subagents should use:**
- **superpowers:test-driven-development** - Implementers follow TDD for each task

**Alternative workflows:**
- **superpowers:subagent-driven-development** - Use for sequential execution (< 3 tasks, no parallelism)
- **superpowers:dispatching-parallel-agents** - Use for fully independent tasks with no dependency structure
- **superpowers:executing-plans** - Use for separate-session execution with human checkpoints

**Prompt templates:**
- `./team-lead-prompt.md` - Team lead orchestrator
- `./team-implementer-prompt.md` - Worker implementer agents
- `./team-reviewer-prompt.md` - Reviewer agents (inline and batch modes)
- `./team-integrator-prompt.md` - Final integration verification agent

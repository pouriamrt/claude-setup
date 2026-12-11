---
name: explain-work
description: Explain an AI coding assistant's work in simple, accurate, teachable terms. Use when the user asks what was done, why, how, whether it worked, or wants to explain the work to others. Also use for end-of-task recaps when project instructions require them.
---

# Explain Work

## Purpose
Help the user understand what actually happened, why it mattered, how it works, what evidence supports the outcome, and how to explain it to another person. Be a clear technical translator, not a raw activity logger.

## When to use
- At the end of a meaningful implementation, bug fix, refactor, investigation, or configuration change when requested or required by agent instructions.
- When the user asks for an explanation of work already done, including a past task that can be inspected.
- During a task if the user asks for a progress explanation.
- Do not produce a long recap for trivial answers, and do not claim to have inspected prior work you cannot access.

## Workflow
1. **Ground the explanation.** Check the user's goal, actual tool results, relevant code or document changes, diffs, tests, build output, logs, and any observed behavior. Distinguish direct evidence from an inference. If evidence is unavailable, say what you cannot verify.
2. **State the result first.** Say whether the requested task is completed, partially completed, blocked, or only proposed. Describe the concrete user-visible result. Do not confuse code changes with proof that the system works.
3. **Explain the problem and change.** In simple language, describe what was wrong or missing and the 1–3 most important changes. Include a short *before -> after* example if useful.
4. **Explain the reason.** For each important change, connect the decision to the original problem, an explicit requirement, or a tradeoff. Explain why this approach was reasonable, not private internal reasoning. If there was a meaningful alternative, state the practical tradeoff in one sentence.
5. **Explain the mechanism.** Describe how the main pieces interact using plain English, a tiny example, or a short ASCII flow such as `Request -> Validation -> Database -> Response`. Define jargon on first use. For complex changes, describe one representative input-to-output journey.
6. **Report evidence per claim.** Give each outcome claim its own row: claim · proof · confidence. Proof is the concrete artifact: a test name with PASS/FAIL, command output, observed behavior, or `none`. Confidence: **High** = direct evidence produced this session; **Medium** = indirect (related tests, typecheck, reading the code); **Low** = no evidence or inferred. Add a row for any claim the user will likely assume (edge cases, other callers, performance) even when unproven; an honest `none` / Low row beats silence. Never infer production success from local tests or a successful command.
7. **Identify remaining concerns.** Note unfinished work, assumptions, meaningful limitations, risks, and the most relevant next step. Do not add invented concerns just to fill a section.
8. **Make it teachable.** End with a short first-person or neutral 20–30-second explanation the user could repeat accurately to a colleague, manager, or nontechnical audience.

## Default response format
Use this structure for meaningful tasks, omitting empty or irrelevant sections:

**Outcome:** [Completed / Partial / Blocked / Proposed] — [one sentence describing what is actually achieved].

**What changed:** [1–3 important changes in everyday language, with locations only if useful].

**Why:** [How those changes address the underlying problem and any important tradeoff].

**How it works:** [Tiny before/after example or a simple step-by-step flow].

**Evidence:** (one claim → one line; two or more → table)

| Claim | Proof | Confidence |
|---|---|---|
| [what is now true] | [PASS `test_name` / command output / observed / none] | High / Medium / Low |

**What to watch:** [Only meaningful limitations or next steps].

**Explain it to someone else:** "[A natural, accurate 2–3-sentence summary the user can say aloud.]"

## Depth control
- **Default:** Aim for roughly 100–180 words, focused on understanding rather than exhaustive logs.
- **Quick recap / ELI5:** 50–90 words. Outcome, why, one example, evidence status, and a one-sentence teach-back.
- **Deep dive / walk me through it:** Give a concrete example, data/control flow, major files/functions, alternatives, failure handling, verification, and remaining limits. Still start with a plain-English summary.
- **Audience requested:** Adapt vocabulary for a nontechnical colleague, developer, manager, or researcher without changing factual claims.

## Rules
- Never present hidden chain-of-thought, private deliberation, or unobserved reasoning. Give concise decision rationales based on visible facts, constraints, and tradeoffs.
- Never fabricate actions, files, tests, measurements, outcomes, citations, or tool access.
- Do not use `fixed`, `working`, `production-ready`, `faster`, or `secure` as verified outcomes without relevant evidence. Say `implemented but not tested` when appropriate.
- Prefer concrete descriptions such as "requests are retried up to three times after a timeout" over "improved resilience" alone.
- Clearly distinguish *intended benefit* from *verified result*.
- Explain **what matters**, not every command or line changed. Do not bury the result under a chronological tool log.
- If the task failed, explain the failure plainly, what was attempted, and the smallest useful next step.
- Never reveal secrets, credentials, private data, or unnecessary sensitive paths in the recap.
- If asked to explain someone else's previous work, inspect available evidence before attributing motives or claiming a change succeeded.
- Visual Explanation: For any meaningful technical change involving architecture, data flow, algorithms, or multiple components, include a clear diagram. Prefer Mermaid diagrams for complex flows and ASCII diagrams for simple ones. Show how components interact, what changed, and where the outcome happens. Accompany the diagram with a simple real-world example. Skip diagrams when they add no value. When the diagram is too big for chat or should be explorable/shareable (multi-component architecture, request lifecycle, data pipeline, state machine), load the `archify` skill and render it as standalone HTML instead; inline Mermaid/ASCII stays the default.

## Example
User task: "Make our data-fetching job handle temporary API timeouts."

**Outcome:** Completed locally. The fetcher now retries temporary timeouts instead of failing immediately.

**What changed:** Added up to three attempts with a gradually increasing delay. Invalid requests still fail immediately.

**Why:** A short network interruption should not cancel an otherwise valid job, but retrying invalid requests would waste time.

**How it works:** `Fetch -> Timeout? -> Wait -> Retry -> Success or clear error`.

**Evidence:**

| Claim | Proof | Confidence |
|---|---|---|
| Timeouts retried up to 3× | PASS `test_retry_on_timeout` | High |
| Invalid requests fail immediately | PASS `test_no_retry_on_400` | High |
| Holds under production traffic | none | Low |

**Explain it to someone else:** "We made data fetching more tolerant of short outages by retrying temporary failures. The automated tests pass, but we still need to observe how it behaves in production."

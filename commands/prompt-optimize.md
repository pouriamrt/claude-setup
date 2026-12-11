---
description: Analyze a draft prompt and output an optimized, ECC-enriched version ready to paste and run. Does NOT execute the task — outputs advisory analysis only.
---

# /prompt-optimize

Analyze and optimize the following prompt for maximum ECC leverage.

## Your Task

Run the following 6-phase analysis pipeline over the user's input below:

0. **Project Detection** — Read CLAUDE.md, detect tech stack from project files (package.json, go.mod, pyproject.toml, etc.)
1. **Intent Detection** — Classify the task type (new feature, bug fix, refactor, research, testing, review, documentation, infrastructure, design)
2. **Scope Assessment** — Evaluate complexity (TRIVIAL / LOW / MEDIUM / HIGH / EPIC), using codebase size as signal if detected
3. **ECC Component Matching** — Map to specific skills, commands, agents, and model tier
4. **Missing Context Detection** — Identify gaps. If 3+ critical items missing, ask the user to clarify before generating
5. **Workflow & Model** — Determine lifecycle position, recommend model tier, and split into multiple prompts if HIGH/EPIC

## Output Requirements

Emit these sections in order:

1. **Diagnosis** — intent, scope rating, and detected stack (one line each)
2. **Recommended ECC components** — skills / commands / agents / model tier, as a short list with a reason per entry
3. **Optimized prompt** — in a fenced block, ready to copy-paste

- Provide both **Full Version** (detailed) and **Quick Version** (compact, varied by intent type)
- Respond in the same language as the user's input
- The optimized prompt must be complete and ready to copy-paste into a new session
- End with a footer offering adjustment or a clear next step for starting a separate execution request

## CRITICAL

Do NOT execute the user's task. Output ONLY the analysis and optimized prompt.
If the user asks for direct execution, explain that `/prompt-optimize` only produces advisory output and tell them to start a normal task request instead.

Note: recommend only skills, commands, and agents that actually exist in this
harness — verify against `~/.claude/skills/`, `~/.claude/commands/`, and
`~/.claude/agents/` before naming one. Refer to skills by name ("use the X
skill"), not as `/...` slash commands, unless they really are commands.

## User Input

$ARGUMENTS

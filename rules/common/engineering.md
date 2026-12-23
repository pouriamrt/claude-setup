# Engineering

Scope: project code. One-off scripts and trivial edits follow `ponytail` — one small test for non-trivial logic, none for trivial changes. On size, ponytail wins; on safety (validation, error handling, secrets), this file wins.

## Pipeline

1. **Reuse first** — stop at the first hit: `gh search repos|code` → vendor docs (Context7 if available) for API and version facts → web search only if both fall short. Check npm/PyPI/crates.io before writing a utility; fork, port, or wrap a project that solves 80%+ over net-new code.
2. **Plan** — 1-2 sentences (files/steps/risks). Multi-file feature or architecture change → `planner` agent.
3. **TDD** where a suite exists. Test → see it FAIL → minimal code → PASS → refactor. Minimum 80% coverage; unit + integration (API endpoints, DB ops) + E2E (critical flows) all required.
4. **Review** — `code-reviewer` agent right after writing, `spec-review` skill for standards + spec; fix CRITICAL + HIGH, MEDIUM where practical.
5. **Commit** — see Git.

Failing test: check isolation and mocks, then fix the implementation, not the test (unless the test is wrong). Test the spec, not the impl: nulls, duplicates, adversarial inputs.

## Style

- Files 200–400 lines, 800 max, organized by feature. Functions <50 lines, nesting ≤4.
- Don't mutate inputs or shared state; return new objects.
- Comments say why, in one line; none for self-evident code. No banner blocks, ASCII art, or section dividers. Docstrings only on public or non-obvious API. Non-obvious constants, workarounds, and known ceilings do get a comment.
- Use constants or config, never hardcoded values.
- Patterns that pay: idempotent ops, explicit state, graceful degradation, checkpointing long jobs; data access behind one interface; one response envelope per API; dependencies passed in, not hardcoded.

## Boundaries & security

- Handle errors at every level; never swallow. Friendly messages to users, detailed context in server logs, secrets in neither.
- Validate at every trust boundary (schema-based where available), fail fast. Never trust API responses, user input, or file content.
- Secrets: env vars or a secret manager, never in code; check required ones at startup; rotate anything exposed.
- Before commit: no secrets · parameterized SQL · sanitized HTML · authn/authz checked · services also get CSRF protection + rate limiting.
- Hallucinated deps → verify on the registry before importing.
- Security issue found → stop, `security-reviewer` agent, fix CRITICAL first, rotate exposed secrets, sweep the codebase for the same bug.

## Git

`<type>: <description>` + optional body; types feat, fix, refactor, docs, test, chore, perf, ci. Attribution is off (`settings.json` `attribution`: empty `commit`/`pr` strings, `sessionUrl: false`). PRs: read the whole branch (`git diff <base>...HEAD`), not the last commit; summary + test-plan TODOs; `push -u` on a new branch.

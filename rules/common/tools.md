# Tools

## Code search — route on what you're hunting

| Hunting | Tool |
|---|---|
| Change impact, untested code, dead code | `code-review-graph` if installed (below) |
| Code: calls, defs, imports, refactorable patterns | `ast-grep` — AST, survives reformatting, never matches comments/strings |
| Text: errors, TODOs, config keys, logs, prose | `Grep` (ripgrep, permission-aware) |
| ripgrep-only flags (`--json`, `--stats`, `--pre`, `--type-add`) | `rg` |
| Layout / filenames | `tree -L <n>` (always depth-limited) / `Glob` |

`ast-grep` refuses the pattern → the target was text; fall back to `Grep`. Skip it for unsupported langs and repos that may not parse (generated code, broken syntax) — it silently misses those. `$VAR` = one node, `$$$` = many. Langs: ts, tsx, js, jsx, py, rs, go, java, cpp, c, cs, php, swift, kotlin, lua, yaml, html, css. npm `@ast-grep/cli` (`ast-grep` + `sg`); a flag or lang looks missing → compare `ast-grep --version` with `npm view @ast-grep/cli version` first; update with `npm i -g @ast-grep/cli@latest`. Beyond one-off `-p` patterns, `ast-grep scan` runs YAML rules (`sgconfig.yml`).

```bash
ast-grep -p 'await $X' --lang ts                                          # find
ast-grep -p 'oldApi($$$)' --rewrite 'newApi($$$)' --lang ts --update-all  # rewrite (--diff previews)
tree -L 2 -I 'node_modules|.venv|__pycache__|dist|.git'
```

Beyond local: `LSP` workspaceSymbol / findReferences / goToDefinition — true reference counts, rename-safe · `gh search code` (all of GitHub).

**code-review-graph** (optional, `uv tool install code-review-graph`) — per-repo `<repo>/.code-review-graph/graph.db`: what the change broke, what's untested, what's dead. CLI: `code-review-graph --help`, `query --help`. Its own `install` adds skills (`review-changes`, `explore-codebase`, `debug-issue`, `refactor-safely`) but also registers an MCP server and edits `CLAUDE.md`; use `--no-instructions` and review the diff (`--dry-run`) first. `detect-changes` never re-parses — use `update --brief`. Outside a git repo a subcommand drops a junk `.code-review-graph/` in cwd.

## Work tools

- GitHub → `gh` CLI.
- **officecli** + skill for `.docx`/`.xlsx`/`.pptx`, over hand-rolled python-docx/openpyxl.
- **outlook-cli** / **teams-cli** + skills for Microsoft 365 mail, calendar and Teams chats (each needs its own `login`).
- **playwright-cli** for browser automation and e2e checks.
- **repomix** repo → one AI-friendly file.

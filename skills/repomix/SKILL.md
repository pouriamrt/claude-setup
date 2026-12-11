---
name: repomix
description: Pack a whole repo (local or remote) into one AI-friendly file for feeding to an LLM. Use when the user wants to dump/export/flatten a codebase into a single file, prep a repo for an LLM/ChatGPT/Gemini, count repo tokens, or mentions "repomix". CLI already installed.
---

# repomix

Packs a codebase into one file (xml default, or markdown/json/plain) for LLM input. CLI is installed (`repomix`, v1.16+).

## Quick start

```bash
repomix                                   # pack cwd -> repomix-output.xml
repomix src docs                          # pack specific dirs
repomix --remote yamadashy/repomix        # pack a GitHub repo (no clone needed)
repomix --stdout | pbcopy                 # or --copy to clipboard
```

## Common recipes

```bash
# Shrink output for tight context windows
repomix --compress --remove-comments --remove-empty-lines

# Only what you need
repomix --include "src/**/*.ts,*.md" --ignore "**/*.test.ts,dist/**"

# Markdown to stdout, no file
repomix --style markdown --stdout

# Token budgeting / analysis
repomix --token-count-tree 100            # tree of files >=100 tokens
repomix --no-files                        # metadata + structure only, no code
repomix --token-budget 200000             # non-zero exit if output exceeds N tokens

# Git context for review/debugging
repomix --include-diffs                   # working + staged diffs
repomix --include-logs --include-logs-count 20
```

## Key flags

- Output: `-o <file>` (`-` = stdout), `--style xml|markdown|json|plain`, `--stdout`, `--copy`, `--split-output 2mb`
- Select: `--include <globs>`, `-i/--ignore <globs>`, `--no-gitignore`, `--no-default-patterns`
- Shrink: `--compress` (Tree-sitter structure only), `--remove-comments`, `--remove-empty-lines`, `--truncate-base64`
- Trim sections: `--no-file-summary`, `--no-directory-structure`, `--no-files`
- Tokens: `--token-count-tree [N]`, `--token-budget <N>`, `--token-count-encoding o200k_base`
- Remote: `--remote <url|user/repo>`, `--remote-branch <name>`
- Custom prompt: `--header-text`, `--instruction-file-path <path>`
- Security: sensitive-data scan is ON by default; `--no-security-check` to skip

## Config

`repomix --init` writes `repomix.config.json` (add `--global` for home dir). Set default `output`, `style`, `include`/`ignore`, and toggles there instead of long CLI lines. Custom path: `-c <path>`.

## Notes

- Default output file is `repomix-output.xml` in cwd — add it to `.gitignore`.
- Runs as an MCP server with `repomix --mcp` (AI tool integration).
- `--watch` re-packs on file change.

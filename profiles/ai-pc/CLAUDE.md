# This machine: `ai-pc` profile

- **Ubuntu**, terminal is bash. Apps came from the repo's `bootstrap.sh`; `bash bootstrap.sh --list` shows each one with its update command.
- **GPU: AMD `gfx1151`, memory shared with the CPU, no CUDA.** Before suggesting or installing an AI tool, check that it supports ROCm or Vulkan. Never install CUDA builds of PyTorch or other packages.
- **Local models**: `llama-cli` and `llama-server` (llama.cpp) run on Vulkan. ROCm is there for PyTorch. GPU problems → `rocm-doctor` skill.
- **Python** comes from uv and **Node** from nvm. Leave Ubuntu's own `python3` alone; no `sudo pip`, no `sudo npm`.
- **Docker** needs `sudo` unless the user joined the `docker` group.

## Code search

- In a repo with a `.codegraph/` folder, use CodeGraph before grep or reading files: the `codegraph_explore` MCP tool, or `codegraph explore "<symbols or question>"` in the shell.
- Every repo gets an index. A session-start hook makes it for the repo the session starts in; after creating, cloning or switching to another repo, run `codegraph init -y` there. Never index the home folder.
- Never run `codegraph install`: it rewrites `~/.claude/CLAUDE.md`, which `install.sh` manages.

## Not installed here

The shared rules name some things this profile leaves out. Use the replacement:

- Agents `planner` and `architect` → the built-in Plan agent.
- Agents `tdd-guide` and `build-error-resolver` → do it yourself, or the built-in general-purpose agent.
- Agent `e2e-runner` → the `playwright-cli` skill. Skills `frontend-patterns` and `coding-standards` → `impeccable` for the interface, `common/engineering.md` for the code.
- For C++, skills `cpp-coding-standards` and `cpp-testing`, agent `cpp-build-resolver` → do it yourself, and check live docs.

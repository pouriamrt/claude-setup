#!/usr/bin/env python3
"""PostToolUse hook (Write|Edit): record prose files touched this session.

Appends qualifying file paths to a per-session state file that the
prose-gate.py Stop hook consumes. Silent on every path (exit 0, no output).
"""

import json
import sys
import tempfile
from pathlib import Path

PROSE_EXTS = {".md", ".mdx", ".txt", ".tex"}
EXCLUDE_NAMES = {"claude.md", "memory.md", "claude.local.md", ".claude.local.md"}
EXCLUDE_PARTS = {".claude", ".agents", ".planning", "node_modules", "memory", ".git"}


def qualifies(raw_path: str) -> bool:
    p = Path(raw_path)
    name = p.name.lower()
    if p.suffix.lower() not in PROSE_EXTS:
        return False
    if name in EXCLUDE_NAMES or name.endswith(".original.md"):
        return False
    if {part.lower() for part in p.parts} & EXCLUDE_PARTS:
        return False
    try:
        tmp = Path(tempfile.gettempdir()).resolve()
        if p.resolve().is_relative_to(tmp):
            return False
    except OSError:
        pass
    return True


def main() -> None:
    # A tracking failure must never surface as a Write/Edit error, so the
    # whole body fails silent; the worst outcome is one missed reminder.
    try:
        # Bytes, not text: Windows decodes piped stdin as cp1252, mangling non-ASCII paths.
        payload = json.load(sys.stdin.buffer)
        file_path = (payload.get("tool_input") or {}).get("file_path") or ""
        if not file_path or not qualifies(file_path):
            return
        session = payload.get("session_id") or "default"
        state = Path(tempfile.gettempdir()) / f"claude-prose-gate-{session}.txt"
        seen = state.read_text(encoding="utf-8").splitlines() if state.exists() else []
        if file_path not in seen:
            with state.open("a", encoding="utf-8") as fh:
                fh.write(file_path + "\n")
    except Exception:
        return


if __name__ == "__main__":
    main()

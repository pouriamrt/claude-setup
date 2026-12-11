#!/usr/bin/env python3
"""Stop hook: scan session-written prose files for AI copy tells.

Reads the file list recorded by prose-gate-track.py, runs the deterministic
copy_scan.py from humanizer-stack over it, and emits a non-blocking
systemMessage reminder when total tells reach THRESHOLD. State is cleared
after every scan, so the gate re-arms only on new prose writes.

Output protocol (Claude Code hook JSON on stdout):
  {}                      -> silent
  {"systemMessage": ...}  -> reminder, session still ends
"""

import json
import subprocess
import sys
import tempfile
import time
from collections import Counter
from pathlib import Path

THRESHOLD = 3
STALE_SECONDS = 48 * 3600
SCANNER = Path.home() / ".agents/skills/humanizer-stack/scripts/copy_scan.py"


def silent() -> None:
    print("{}")


def reap_stale_state(now: float) -> None:
    """Drop state files from dead sessions; the bash pre-gate in settings.json
    launches Python whenever ANY state file exists, so orphans cost every turn."""
    for orphan in Path(tempfile.gettempdir()).glob("claude-prose-gate-*.txt"):
        try:
            if now - orphan.stat().st_mtime > STALE_SECONDS:
                orphan.unlink(missing_ok=True)
        except OSError:
            continue


def main() -> None:
    try:
        payload = json.load(sys.stdin)
    except (json.JSONDecodeError, ValueError):
        payload = {}
    reap_stale_state(time.time())
    session = payload.get("session_id") or "default"
    state = Path(tempfile.gettempdir()) / f"claude-prose-gate-{session}.txt"
    if not state.exists():
        silent()
        return

    lines = state.read_text(encoding="utf-8").splitlines()
    state.unlink(missing_ok=True)
    files = [f for f in dict.fromkeys(lines) if f.strip() and Path(f).exists()]
    if not files or not SCANNER.exists():
        silent()
        return

    try:
        proc = subprocess.run(
            [sys.executable, str(SCANNER), "--json", "--", *files],
            capture_output=True,
            text=True,
            encoding="utf-8",
            timeout=30,
        )
        result = json.loads(proc.stdout)
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError, ValueError):
        silent()
        return

    hits = result.get("hits", [])
    count = result.get("count", 0)
    if count < THRESHOLD:
        silent()
        return

    top = ", ".join(f"{rule} x{n}" for rule, n in Counter(h["id"] for h in hits).most_common(3))
    n_files = len({h["file"] for h in hits})
    msg = (
        f"Prose gate: {count} AI copy tells in {n_files} file(s) ({top}). "
        "Consider a humanizer pass (surface), then structural-humanizer for long-form. "
        "Mark intentional lines with 'copy-ignore'."
    )
    print(json.dumps({"systemMessage": msg}))


if __name__ == "__main__":
    main()

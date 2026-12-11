#!/usr/bin/env python3
"""Self-check for prose-gate hooks. Run: python test_prose_gate.py

Assert-based, no framework. Exercises tracker filtering, gate reminder,
re-arm behavior, and stale-state reaping via the real scripts as subprocesses.
Sample files live in a home-relative dir because the tracker excludes the
system temp dir by design.
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

HOOKS = Path(__file__).parent.parent / "hooks"
# Not under ~/.claude or system temp: the tracker excludes both by design.
WORK = Path.home() / "prose-gate-test-tmp"
SID = f"prosetest-{os.getpid()}"
STATE = Path(tempfile.gettempdir()) / f"claude-prose-gate-{SID}.txt"

SLOP = (
    "This tool is a game-changer — it will transform your workflow.\n"
    "It's not just fast, it's effortless. In conclusion, delve in.\n"
)
CLEAN = "We built a cache. Page loads dropped from 900ms to 200ms.\n"


def run(script: str, payload: dict) -> str:
    proc = subprocess.run(
        [sys.executable, str(HOOKS / script)],
        # Claude Code sends hook stdin as raw UTF-8, not \u-escaped, so mirror that.
        input=json.dumps(payload, ensure_ascii=False),
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=60,
    )
    assert proc.returncode == 0, f"{script} exited {proc.returncode}: {proc.stderr}"
    return proc.stdout.strip()


def track(path: str) -> str:
    return run("prose-gate-track.py", {"session_id": SID, "tool_input": {"file_path": path}})


def gate() -> str:
    return run("prose-gate.py", {"session_id": SID})


def main() -> None:
    WORK.mkdir(parents=True, exist_ok=True)
    slop = WORK / "slop.md"
    clean = WORK / "clean.md"
    slop.write_text(SLOP, encoding="utf-8")
    clean.write_text(CLEAN, encoding="utf-8")
    try:
        # tracker: prose file recorded once, dedup on second write
        track(str(slop))
        track(str(slop))
        assert STATE.read_text(encoding="utf-8").splitlines() == [str(slop)], "tracker record/dedup"

        # tracker: excluded paths never recorded
        before = STATE.read_text(encoding="utf-8")
        for bad in (
            str(WORK / "app.py"),
            str(Path.home() / "CLAUDE.md"),
            str(Path.home() / ".claude" / "notes.md"),
            str(Path(tempfile.gettempdir()) / "x.md"),
        ):
            track(bad)
        assert STATE.read_text(encoding="utf-8") == before, "tracker exclusions"

        # tracker: malformed payload must not crash (returncode asserted in run)
        run("prose-gate-track.py", {"tool_input": {}})

        # gate: slop over threshold -> reminder; state cleared -> silent re-run
        out = json.loads(gate())
        assert "systemMessage" in out and "copy tells" in out["systemMessage"], f"gate reminder: {out}"
        assert not STATE.exists(), "gate clears state"
        assert json.loads(gate()) == {}, "gate re-arm silence"

        # gate: clean prose stays silent
        track(str(clean))
        assert json.loads(gate()) == {}, "gate clean silence"

        # tracker: non-ASCII path survives raw UTF-8 stdin (cp1252 decode stored mojibake)
        uni = WORK / "slöp-ü.md"
        uni.write_text(SLOP, encoding="utf-8")
        track(str(uni))
        assert STATE.read_text(encoding="utf-8").splitlines() == [str(uni)], "tracker non-ASCII path"
        assert "systemMessage" in json.loads(gate()), "gate scans non-ASCII path"

        # gate: stale orphan state reaped, fresh one kept
        orphan = Path(tempfile.gettempdir()) / "claude-prose-gate-orphan-selftest.txt"
        orphan.write_text("x\n", encoding="utf-8")
        old = time.time() - 3 * 24 * 3600
        os.utime(orphan, (old, old))
        track(str(clean))
        gate()
        assert not orphan.exists(), "stale state reaped"
    finally:
        shutil.rmtree(WORK, ignore_errors=True)
        STATE.unlink(missing_ok=True)
    print("prose-gate self-check: all assertions passed")


if __name__ == "__main__":
    main()

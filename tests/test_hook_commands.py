"""The one-line hook commands in settings.base.json start Python only for prose files."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SETTINGS = json.loads((Path(__file__).parent.parent / "settings.base.json").read_text(encoding="utf-8"))
GIT_BASH = Path(r"C:\Program Files\Git\bin\bash.exe")
SHELLS = [str(GIT_BASH)] if GIT_BASH.exists() else [s for s in (shutil.which("bash"), shutil.which("sh")) if s]


def command(event: str, script: str) -> str:
    return next(h["command"] for g in SETTINGS["hooks"][event] for h in g["hooks"] if script in h["command"])


class HookCommands(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)

    def starts_python(self, cmd: str, payload: dict, separators: tuple[str, str] = (",", ":")) -> bool:
        data = json.dumps(payload, ensure_ascii=False, separators=separators).encode()
        seen = set()
        for shell in SHELLS:
            # A stand-in `python` that proves it ran and got the whole payload.
            run = subprocess.run(
                [shell, "-c", "python() { echo RAN; cat; }; " + cmd],
                input=data, capture_output=True, timeout=20, check=True,
                env={**os.environ, "TMPDIR": self.tmp.as_posix()},
            )
            self.assertEqual(run.stderr, b"")
            if run.stdout.startswith(b"RAN"):
                self.assertEqual(run.stdout.split(b"\n", 1)[1], data)
            seen.add(run.stdout.startswith(b"RAN"))
        self.assertEqual(len(seen), 1, "shells disagree")
        return seen.pop()

    def test_track(self) -> None:
        cmd = command("PostToolUse", "prose-gate-track.py")
        for path, content, want in [
            ("C:\\docs\\notes.md", "x", True),
            ("/docs/Füße.MD", "x", True),
            ("/docs/a.mdx", "x", True),
            ("/docs/a.txt", "x", True),
            ("/docs/a.tex", "x", True),
            ("/src/app.py", "x", False),
            ("/src/app.py", 'see "README.md" and notes.txt here', False),
            ("/src/app.py", "y" * 1_000_000, False),
            ("/docs/big.md", "y" * 1_000_000, True),
        ]:
            for seps in ((",", ":"), (", ", ": ")):
                with self.subTest(path=path, size=len(content), seps=seps):
                    payload = {"session_id": "s", "tool_input": {"file_path": path, "content": content}}
                    self.assertIs(self.starts_python(cmd, payload, seps), want)

    def test_stop_scans_only_this_session(self) -> None:
        cmd = command("Stop", "prose-gate.py")
        (self.tmp / "claude-prose-gate-mine.txt").touch()
        for seps in ((",", ":"), (", ", ": ")):
            self.assertTrue(self.starts_python(cmd, {"session_id": "mine", "last_assistant_message": "hi"}, seps))
            self.assertFalse(self.starts_python(cmd, {"session_id": "other", "last_assistant_message": "hi"}, seps))


if __name__ == "__main__":
    unittest.main()

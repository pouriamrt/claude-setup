import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).parent.parent / "scripts" / "reconcile.py"
sys.path.insert(0, str(SCRIPT.parent))

from reconcile import Item, to_remove, wanted  # noqa: E402


class Wanted(unittest.TestCase):
    def test_name_per_kind(self) -> None:
        for kind, line, names in [
            ("plugin", "tool@market owner/repo off", {"tool@market"}),
            ("mcp", "graph graph serve --mcp", {"graph"}),
            ("skill", "owner/repo writer old-writer", {"writer"}),
            ("clone", "owner/repo dest skills/one skills/two", {"one", "two"}),
            ("ecc", "agents/code-reviewer.md", {"agents/code-reviewer.md"}),
            ("own", "skill explain", {"explain"}),
            ("command", "command gloop", {"gloop"}),
            ("toolskill", "office-cli|see docs|office skills claude", {"office-cli"}),
        ]:
            with self.subTest(kind=kind):
                self.assertEqual(wanted(kind, [line]), names)

    def test_own_list_keeps_skills_and_commands_apart(self) -> None:
        lines = ["skill explain", "command gloop"]
        self.assertEqual(wanted("own", lines), {"explain"})
        self.assertEqual(wanted("command", lines), {"gloop"})

    def test_a_tool_without_a_skill_command_wants_no_skill(self) -> None:
        self.assertEqual(wanted("toolskill", ["gh|see docs|"]), set())


class ToRemove(unittest.TestCase):
    STATE = [Item("mcp", "graph", "x"), Item("mcp", "browser", "y")]

    def test_only_items_that_left_the_list(self) -> None:
        self.assertEqual(to_remove(self.STATE, {"mcp": ["graph serve", "new run"]}), ([self.STATE[1]], []))

    def test_unreadable_or_blank_list_removes_nothing(self) -> None:
        for lines in (None, [], ["# all gone", ""]):
            with self.subTest(lines=lines):
                items, errors = to_remove(self.STATE, {"mcp": lines})
                self.assertEqual(items, [])
                self.assertEqual(len(errors), 1)
                self.assertIn("mcp.txt", errors[0])

    def test_the_word_none_empties_a_list_on_purpose(self) -> None:
        self.assertEqual(to_remove(self.STATE, {"mcp": ["none"]}), (self.STATE, []))


class CommandLine(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)
        self.lists, self.local = self.dir / "lists", self.dir / "local"
        self.lists.mkdir()
        self.local.mkdir()

    def run_cli(self, state: str) -> tuple[int, list[str], str]:
        (self.dir / "state").write_text(state, encoding="utf-8", newline="")
        args = ["--state", self.dir / "state", "--lists", self.lists, "--local", self.local]
        run = subprocess.run([sys.executable, SCRIPT, *args], capture_output=True, check=False)
        return run.returncode, run.stdout.decode().splitlines(), run.stderr.decode()

    def test_windows_line_endings_spaces_and_no_final_newline(self) -> None:
        (self.lists / "mcp.txt").write_bytes(b"graph serve\r\n  browser run  ")
        self.assertEqual(self.run_cli("mcp\tgraph\tx\r\nmcp\tbrowser\ty"), (0, [], ""))

    def test_private_list_keeps_its_items(self) -> None:
        (self.lists / "mcp.txt").write_text("none\n")
        (self.local / "mcp.txt").write_text("graph serve\n")
        self.assertEqual(self.run_cli("mcp\tgraph\tx\nmcp\tbrowser\ty\n"), (0, ["mcp\tbrowser\ty"], ""))

    def test_missing_list_stops_only_its_own_kind(self) -> None:
        (self.lists / "skills.txt").write_text("none\n")
        rc, out, err = self.run_cli("mcp\tgraph\tx\nskill\twriter\to/r\n")
        self.assertEqual((rc, out), (2, ["skill\twriter\to/r"]))
        self.assertIn("mcp.txt", err)

    def test_unreadable_private_list_removes_nothing(self) -> None:
        (self.lists / "mcp.txt").write_text("browser run\n")
        (self.local / "mcp.txt").mkdir()
        rc, out, _ = self.run_cli("mcp\tgraph\tx\n")
        self.assertEqual((rc, out), (2, []))

    def test_malformed_state_line_is_reported_and_removes_nothing(self) -> None:
        (self.lists / "mcp.txt").write_text("none\n")
        rc, out, err = self.run_cli("mcp graph\nweird\tthing\tx\nmcp\t\tx\n")
        self.assertEqual((rc, out), (2, []))
        self.assertEqual(len(err.splitlines()), 3)

    def test_no_state_file(self) -> None:
        args = ["--state", self.dir / "absent", "--lists", self.lists, "--local", self.local]
        run = subprocess.run([sys.executable, SCRIPT, *args], capture_output=True, check=False)
        self.assertEqual((run.returncode, run.stdout), (0, b""))


if __name__ == "__main__":
    unittest.main()

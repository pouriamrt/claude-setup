"""Tests for scripts/merge_settings.py. Run: python -m unittest tests/test_merge_settings.py"""

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
from merge_settings import combine, merge  # noqa: E402

SCRIPT = ROOT / "scripts" / "merge_settings.py"
OWNED = "bash ~/.claude/hooks/shared/simplify-gate.sh"
PERSONAL = "python ~/.claude/hooks/notes_sync.py --stdin"
LEGACY = ["hooks/(simplify|memory-reminder|prose-gate)"]


def group(cmd: str, matcher: str | None = None) -> dict:
    g: dict[str, object] = {"hooks": [{"type": "command", "command": cmd}]}
    if matcher:
        g["matcher"] = matcher
    return g


BASE = {
    "outputStyle": "Explanatory",
    "env": {"A": "1"},
    "permissions": {"defaultMode": "auto"},
    "hooks": {"Stop": [group(OWNED)]},
}


def cmds(settings: dict, event: str) -> list[str]:
    return [h["command"] for g in settings.get("hooks", {}).get(event, []) for h in g["hooks"]]


class MergeTests(unittest.TestCase):
    def test_scalar_base_wins(self):
        self.assertEqual(merge(BASE, {"outputStyle": "Other"}, [])["outputStyle"], "Explanatory")

    def test_unowned_keys_untouched(self):
        out = merge(BASE, {"model": "opus", "enabledPlugins": {"x@y": True}}, [])
        self.assertEqual(out["model"], "opus")
        self.assertEqual(out["enabledPlugins"], {"x@y": True})

    def test_owned_hooks_replaced_not_duplicated(self):
        once = merge(BASE, {}, [])
        twice = merge(BASE, once, [])
        self.assertEqual(cmds(twice, "Stop"), [OWNED])

    def test_personal_hooks_kept(self):
        out = merge(BASE, {"hooks": {"Stop": [group(PERSONAL)], "PostToolUse": [group(PERSONAL, "Write")]}}, [])
        self.assertIn(PERSONAL, cmds(out, "Stop"))
        self.assertEqual(cmds(out, "PostToolUse"), [PERSONAL])

    def test_legacy_entries_removed(self):
        target = {"hooks": {"Stop": [group("bash C:/Users/<you>/.claude/hooks/simplify-gate.sh"), group(PERSONAL)]}}
        out = merge(BASE, target, LEGACY)
        self.assertEqual(sorted(cmds(out, "Stop")), sorted([OWNED, PERSONAL]))

    def test_env_merged_per_key(self):
        out = merge(BASE, {"env": {"A": "0", "SECRET_THING": "keep"}}, [])
        self.assertEqual(out["env"], {"A": "1", "SECRET_THING": "keep"})

    def test_permissions_merged_per_key(self):
        out = merge(BASE, {"permissions": {"allow": ["Bash(ls)"], "defaultMode": "plan"}}, [])
        self.assertEqual(out["permissions"], {"allow": ["Bash(ls)"], "defaultMode": "auto"})

    def test_inputs_not_mutated(self):
        target = {"hooks": {"Stop": [group(PERSONAL)]}}
        snapshot = json.dumps(target)
        merge(BASE, target, [])
        self.assertEqual(json.dumps(target), snapshot)


class CliTests(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())
        self.base = self.dir / "base.json"
        self.base.write_text(json.dumps(BASE), encoding="utf-8")
        self.target = self.dir / "settings.json"

    def run_cli(self, *extra: str) -> subprocess.CompletedProcess:
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--base", str(self.base), "--target", str(self.target), *extra],
            capture_output=True, text=True,
        )

    def test_bom_tolerated(self):
        self.target.write_bytes(b"\xef\xbb\xbf" + json.dumps({"model": "opus"}).encode())
        self.assertEqual(self.run_cli().returncode, 0)
        out = json.loads(self.target.read_text(encoding="utf-8"))
        self.assertEqual(out["model"], "opus")
        self.assertEqual(out["outputStyle"], "Explanatory")

    def test_invalid_json_exit2_no_write(self):
        self.target.write_text("{not json", encoding="utf-8")
        r = self.run_cli()
        self.assertEqual(r.returncode, 2)
        self.assertEqual(self.target.read_text(encoding="utf-8"), "{not json")
        self.assertEqual(list(self.dir.glob("settings.json.bak-*")), [])

    def test_backup_written(self):
        self.target.write_text(json.dumps({"model": "opus"}), encoding="utf-8")
        self.assertEqual(self.run_cli().returncode, 0)
        self.assertEqual(len(list(self.dir.glob("settings.json.bak-*"))), 1)

    def test_no_change_no_backup(self):
        self.target.write_text(json.dumps({"model": "opus"}), encoding="utf-8")
        self.run_cli()
        for b in self.dir.glob("settings.json.bak-*"):
            b.unlink()
        self.assertEqual(self.run_cli().returncode, 0)
        self.assertEqual(list(self.dir.glob("settings.json.bak-*")), [])

    def test_missing_target_created(self):
        self.assertEqual(self.run_cli().returncode, 0)
        self.assertEqual(json.loads(self.target.read_text(encoding="utf-8"))["outputStyle"], "Explanatory")

    def test_dry_run_writes_nothing(self):
        self.target.write_text("{}", encoding="utf-8")
        self.assertEqual(self.run_cli("--dry-run").returncode, 0)
        self.assertEqual(self.target.read_text(encoding="utf-8"), "{}")


class CombineTests(unittest.TestCase):
    EXTRA = {
        "outputStyle": "Plain",
        "env": {"B": "2"},
        "hooks": {"Stop": [group("bash ~/.claude/hooks/shared/more.sh")], "SessionStart": [group("tool hook")]},
    }

    def test_extra_is_added_to_the_base(self):
        out = combine(BASE, self.EXTRA)
        self.assertEqual(out["outputStyle"], "Plain")
        self.assertEqual(out["env"], {"A": "1", "B": "2"})
        self.assertEqual(out["permissions"], BASE["permissions"])
        self.assertEqual(cmds(out, "Stop"), [OWNED, "bash ~/.claude/hooks/shared/more.sh"])
        self.assertEqual(cmds(out, "SessionStart"), ["tool hook"])

    def test_inputs_not_mutated(self):
        before = json.dumps([BASE, self.EXTRA])
        combine(BASE, self.EXTRA)["hooks"]["Stop"].clear()
        self.assertEqual(json.dumps([BASE, self.EXTRA]), before)

    def test_command_line_twice_keeps_each_hook_once(self):
        with tempfile.TemporaryDirectory() as d:
            base, extra, target = (Path(d) / n for n in ("base.json", "extra.json", "settings.json"))
            base.write_text(json.dumps(BASE))
            extra.write_text(json.dumps(self.EXTRA))
            target.write_text(json.dumps({"hooks": {"Stop": [group(PERSONAL)]}}))
            args = [sys.executable, str(SCRIPT), "--base", str(base), "--extra", str(extra), "--target", str(target)]
            for _ in range(2):
                subprocess.run([*args, "--legacy-hook-pattern", "^tool hook$"], check=True, capture_output=True)
            out = json.loads(target.read_text())
        self.assertEqual(cmds(out, "Stop"), [PERSONAL, OWNED, "bash ~/.claude/hooks/shared/more.sh"])
        self.assertEqual(cmds(out, "SessionStart"), ["tool hook"])


if __name__ == "__main__":
    unittest.main()

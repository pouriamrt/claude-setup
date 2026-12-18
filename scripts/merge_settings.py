"""Merge claude-setup base settings into ~/.claude/settings.json.

Ownership rules:
- Every top-level key in the base is owned: base value wins.
- `env` and `permissions` merge per sub-key, so local keys survive.
- `hooks`: per event, drop matcher groups whose every command is owned
  (contains OWNED_MARK) or matches a legacy pattern, then append the base groups.
- Keys absent from the base are never touched.

Usage: merge_settings.py --base FILE [--extra FILE] --target FILE [--legacy-hook-pattern RE ...] [--dry-run]
--extra (a profile's settings) is added to the base first, so both count as one base.
Exit 0 on write or no-op, 2 when the target is not valid JSON (nothing written).
"""

import argparse
import copy
import json
import re
import shutil
import sys
from datetime import datetime
from pathlib import Path

OWNED_MARK = "/.claude/hooks/shared/"
PER_KEY = ("env", "permissions")


def _group_commands(group: dict) -> list[str]:
    return [h.get("command", "") for h in group.get("hooks", [])]


def _is_owned(group: dict, legacy: list[re.Pattern[str]]) -> bool:
    commands = _group_commands(group)
    return bool(commands) and all(OWNED_MARK in c or any(p.search(c) for p in legacy) for c in commands)


def _merge_hooks(base: dict, target: dict, legacy: list[re.Pattern[str]]) -> dict:
    out = {}
    for event in dict.fromkeys([*target, *base]):
        kept = [g for g in target.get(event, []) if not _is_owned(g, legacy)]
        merged = kept + copy.deepcopy(base.get(event, []))
        if merged:
            out[event] = merged
    return out


def combine(base: dict, extra: dict) -> dict:
    """Return base with extra added: hooks appended per event, env and permissions per sub-key. Inputs are not mutated."""
    out = copy.deepcopy(base)
    for key, value in copy.deepcopy(extra).items():
        if key == "hooks":
            hooks = out.setdefault("hooks", {})
            for event, groups in value.items():
                hooks[event] = hooks.get(event, []) + groups
        elif key in PER_KEY:
            out[key] = {**out.get(key, {}), **value}
        else:
            out[key] = value
    return out


def merge(base: dict, target: dict, legacy: list[str]) -> dict:
    """Return a new settings dict: target with base-owned keys applied. Inputs are not mutated."""
    patterns = [re.compile(p) for p in legacy]
    out = copy.deepcopy(target)
    for key, value in base.items():
        if key == "hooks":
            out["hooks"] = _merge_hooks(value, out.get("hooks", {}), patterns)
        elif key in PER_KEY and isinstance(value, dict):
            out[key] = {**out.get(key, {}), **copy.deepcopy(value)}
        else:
            out[key] = copy.deepcopy(value)
    return out


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description="Merge claude-setup base settings into settings.json.")
    ap.add_argument("--base", type=Path, required=True)
    ap.add_argument("--extra", type=Path)
    ap.add_argument("--target", type=Path, required=True)
    ap.add_argument("--legacy-hook-pattern", action="append", default=[])
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args(argv)

    base = json.loads(a.base.read_text(encoding="utf-8-sig"))
    if a.extra:
        base = combine(base, json.loads(a.extra.read_text(encoding="utf-8-sig")))
    target: dict = {}
    if a.target.exists():
        try:
            target = json.loads(a.target.read_text(encoding="utf-8-sig") or "{}")
        except json.JSONDecodeError as e:
            print(f"merge_settings: {a.target} is not valid JSON ({e}); nothing written", file=sys.stderr)
            return 2

    merged = merge(base, target, a.legacy_hook_pattern)
    if merged == target and a.target.exists():
        print("merge_settings: settings already up to date")
        return 0
    if a.dry_run:
        print(json.dumps(merged, indent=2))
        return 0
    if a.target.exists():
        stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
        shutil.copy2(a.target, a.target.with_name(f"{a.target.name}.bak-{stamp}"))
    a.target.parent.mkdir(parents=True, exist_ok=True)
    a.target.write_text(json.dumps(merged, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"merge_settings: wrote {a.target}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

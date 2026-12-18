"""List the installed items that are no longer on any list.

The state file holds what install.sh itself installed, one item per line: kind<TAB>name<TAB>detail.
An item leaves only when its list was read and says so. A list that is missing, unreadable or
blank while the state has items of its kind is reported instead; the single word `none`
empties a list on purpose.

Usage: reconcile.py --state FILE --lists DIR --local DIR
Prints the items to remove as state lines. Exit 0, or 2 when something was reported on stderr.
"""

import argparse
import sys
from pathlib import Path
from typing import NamedTuple

LIST_FILES = {
    "plugin": "plugins.txt",
    "mcp": "mcp.txt",
    "skill": "skills.txt",
    "clone": "clone.txt",
    "ecc": "ecc.txt",
    "own": "own.txt",
    "command": "own.txt",
    "toolskill": "tools.txt",
}


class Item(NamedTuple):
    kind: str
    name: str
    detail: str


def _usable(lines: list[str]) -> list[str]:
    return [s for s in map(str.strip, lines) if s and not s.startswith("#")]


def wanted(kind: str, lines: list[str]) -> set[str]:
    """Names on a list, spelled as in the state file."""
    names: set[str] = set()
    for line in _usable(lines):
        words = line.split()
        if line == "none":
            continue
        if kind == "skill":
            names.update(words[1:2])
        elif kind == "clone":
            names.update(path.rstrip("/").rsplit("/", 1)[-1] for path in words[2:])
        elif kind in ("own", "command"):
            if words[0] == ("skill" if kind == "own" else "command"):
                names.update(words[1:2])
        elif kind == "toolskill":
            binary, _, skill_command = line.split("|", 2) if line.count("|") >= 2 else (line, "", "")
            if skill_command:
                names.add(binary)
        else:
            names.add(words[0])
    return names


def to_remove(state: list[Item], lists: dict[str, list[str] | None]) -> tuple[list[Item], list[str]]:
    """Items to remove, and the reasons why other kinds were left alone. None means unreadable."""
    items: list[Item] = []
    errors: list[str] = []
    for kind in dict.fromkeys(item.kind for item in state):
        lines = lists.get(kind)
        if lines is None or not _usable(lines):
            problem = "cannot be read" if lines is None else "is empty"
            errors.append(f"{LIST_FILES[kind]} {problem}: no {kind} removed (write `none` in it to remove them all)")
            continue
        keep = wanted(kind, lines)
        items += [item for item in state if item.kind == kind and item.name not in keep]
    return items, errors


def read_lists(folder: Path, local: Path) -> dict[str, list[str] | None]:
    """Each kind's public and private lines together; one unreadable or blank file spoils the kind."""
    out: dict[str, list[str] | None] = {}
    for kind, name in LIST_FILES.items():
        files = [folder / name] + ([local / name] if (local / name).exists() else [])
        try:
            parts = [f.read_text(encoding="utf-8-sig").splitlines() for f in files]
        except (OSError, UnicodeDecodeError):
            out[kind] = None
            continue
        out[kind] = [line for part in parts for line in part] if all(map(_usable, parts)) else []
    return out


def read_state(path: Path) -> tuple[list[Item], list[str]]:
    items: list[Item] = []
    errors: list[str] = []
    if not path.exists():
        return items, errors
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        fields = line.split("\t")
        if len(fields) == 3 and fields[0] in LIST_FILES and fields[1]:
            items.append(Item(*fields))
        elif line.strip():
            errors.append(f"{path.name} line {number} is not valid; ignored")
    return items, errors


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description="List installed items that left the lists.")
    ap.add_argument("--state", type=Path, required=True)
    ap.add_argument("--lists", type=Path, required=True)
    ap.add_argument("--local", type=Path, required=True)
    a = ap.parse_args(argv)
    state, errors = read_state(a.state)
    items, blocked = to_remove(state, read_lists(a.lists, a.local))
    sys.stdout.write("".join("\t".join(item) + "\n" for item in items))
    for message in [*errors, *blocked]:
        print(message, file=sys.stderr)
    return 2 if errors or blocked else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

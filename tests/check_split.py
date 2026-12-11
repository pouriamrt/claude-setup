"""Check that splitting instruction files into shared + personal parts lost no line.

Every non-blank line of each SOURCE must appear (whitespace-normalised) in one of
the --repo files, the --personal file, or the --dropped file (lines deliberately
rewritten or removed; keep that file outside the repo, it may quote personal text).

Usage: python check_split.py SRC... --repo F... --personal F [--dropped F]
Exit 0 when every line is covered, 1 otherwise (orphans printed).
"""

import argparse
import re
import sys
from pathlib import Path


def norm(line: str) -> str:
    return re.sub(r"\s+", " ", line).strip()


def lines_of(path: Path) -> list[str]:
    return [n for n in (norm(x) for x in path.read_text(encoding="utf-8-sig").splitlines()) if n]


def orphans(sources: list[Path], covered_files: list[Path]) -> list[tuple[Path, str]]:
    covered = set()
    for f in covered_files:
        if f.exists():
            covered.update(lines_of(f))
    return [(s, ln) for s in sources for ln in lines_of(s) if ln not in covered]


def main(argv: list[str]) -> int:
    sys.stdout.reconfigure(encoding="utf-8")  # Windows consoles default to cp1252
    ap = argparse.ArgumentParser()
    ap.add_argument("sources", nargs="+", type=Path)
    ap.add_argument("--repo", nargs="+", type=Path, required=True)
    ap.add_argument("--personal", type=Path, required=True)
    ap.add_argument("--dropped", type=Path)
    a = ap.parse_args(argv)
    files = [*a.repo, a.personal] + ([a.dropped] if a.dropped else [])
    missing = [f for f in [*a.repo, a.personal] if not f.exists()]
    if missing:
        print("missing:", *missing)
        return 1
    bad = orphans(a.sources, files)
    for src, ln in bad:
        print(f"{src.name}: {ln[:100]}")
    print(f"{len(bad)} orphan line(s)")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

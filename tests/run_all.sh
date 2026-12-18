#!/usr/bin/env bash
# Run every test; name the ones that fail. check_split.py needs arguments, so it is not a test.
cd "$(dirname "$0")/.." || exit 1
export PYTHONIOENCODING=utf-8
failed=()
for t in tests/test_*.sh;  do echo "== $t"; bash "$t" || failed+=("$t"); done
for t in tests/test_*.py;  do echo "== $t"; python "$t" || failed+=("$t"); done
for t in tests/*.test.mjs; do echo "== $t"; node "$t" || failed+=("$t"); done
[ ${#failed[@]} -eq 0 ] || { printf 'FAILED: %s\n' "${failed[@]}"; exit 1; }
echo "all tests passed"

---
paths:
  - "**/*.py"
  - "**/*.pyi"
---
# Python

Base rules: `common/engineering.md`. Tool commands: `CLAUDE.md` Defaults. Idioms → `python-patterns` skill; pytest patterns → `python-testing` skill. No format or type-check hook is registered, so run them yourself.

## Style

- PEP 8; type annotations on every function signature; `uv run ty check --error-on-warning` (install with `uv tool install ty`; it has no `--strict` — tighten via `[tool.ty.rules]` in `pyproject.toml`).
- `uv run ruff format` + `uv run ruff check --fix`, configured in `pyproject.toml`.
- Immutable by default: `@dataclass(frozen=True)` or `NamedTuple`; plain `@dataclass` for DTOs.
- `logging`, not `print()`, outside throwaway scripts.
- Context managers for resources; generators for lazy, memory-light iteration.
- Interface contracts: `typing.Protocol` + dependency injection.

## Extension points

`pluggy` is the default (hookspecs/hookimpls; `pm.load_setuptools_entrypoints("myapp")` for installed plugins). Lighter options when hooks are overkill:

| Approach | Best for |
|---|---|
| `pluggy` | Plugin systems: named hooks, many implementations, call ordering |
| Decorator registry (`_registry[name] = fn`) | Single-package, function-based handlers |
| Entry points (`[project.entry-points."myapp.plugins"]` + `importlib.metadata.entry_points(group=...)`) | Cross-package installable plugins without pluggy |
| `__init_subclass__` | Class hierarchies that auto-register |

## Security

- Secrets via `os.environ["KEY"]`, so a missing key fails fast with `KeyError`. Add `python-dotenv` only if the project already uses `.env` files.
- `uv run bandit -r src/` (bandit is a dev-dep).

## Testing

- pytest; categorize with `@pytest.mark.unit` / `@pytest.mark.integration`.
- Coverage: `uv add --dev pytest-cov`, then `uv run pytest --cov=src --cov-report=term-missing`.
- **Hypothesis by default for pure logic.** Before writing a batch of example tests, ask whether there is a property. One `@given` test finds the edge cases you didn't think of (empty, huge, unicode, NaN, duplicates, adversarial inputs) and shrinks failures to a minimal repro.

```python
from hypothesis import given, strategies as st

@given(st.lists(st.integers()))
def test_sort_idempotent(xs):
    assert sorted(sorted(xs)) == sorted(xs)
```

Always use it for: parse/serialize round-trips (`parse(dump(x)) == x`) · encoding, normalization, sanitization idempotence (`f(f(x)) == f(x)`) · algorithms checked against a brute-force oracle · numeric/string/collection inputs at a trust boundary · refactors with the old implementation as oracle (`new(x) == old(x)`). Example-based tests stay right for business scenarios, regression pins for known bugs, and I/O-heavy integration tests.

Strategies: `st.text()`, `st.integers()`, `st.floats(allow_nan=False)`, `st.lists(...)`, `st.builds(Model, ...)`, `st.sampled_from([...])`; reuse via `@st.composite`. Install: `uv add --dev hypothesis`.

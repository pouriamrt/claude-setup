---
name: python-testing
description: Local pytest conventions, including async FastAPI fixtures. Use when writing or running pytest tests.
metadata:
  origin: ECC
---

# Python Testing

Run every `pytest` command as `uv run pytest`: bare `pytest` is the system copy and can't import project dependencies.

TDD, coverage, markers and Hypothesis: `rules/common/engineering.md` and `rules/python/python.md`.

## Async fixture (FastAPI)

`ASGITransport` does not run lifespan events. Install `asgi-lifespan` and wrap the client in `LifespanManager` when the app uses startup or shutdown handlers. See [FastAPI's async testing guidance](https://github.com/fastapi/fastapi/blob/master/docs/en/docs/advanced/async-tests.md).

```python
import pytest_asyncio
from asgi_lifespan import LifespanManager
from httpx import ASGITransport, AsyncClient

@pytest_asyncio.fixture
async def async_client():
    app = create_app()  # Returns a FastAPI application
    async with LifespanManager(app) as manager:
        async with AsyncClient(transport=ASGITransport(app=manager.app), base_url="http://test") as client:
            yield client
```

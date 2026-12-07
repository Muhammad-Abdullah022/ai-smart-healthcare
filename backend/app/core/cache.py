"""A tiny in-memory cache for answers that rarely change (city lists, test lists).

Kept per database, so tests (each with their own database) never see each other's data.
"""
import time
from typing import Any, Awaitable, Callable

_store: dict[tuple, tuple[float, Any]] = {}


async def cached(db: Any, key: tuple, ttl: float, make: Callable[[], Awaitable[Any]]) -> Any:
    k = (id(db), *key)
    hit = _store.get(k)
    now = time.monotonic()
    if hit and hit[0] > now:
        return hit[1]
    value = await make()
    _store[k] = (now + ttl, value)
    if len(_store) > 500:  # never grows without limit
        for old in sorted(_store, key=lambda x: _store[x][0])[:100]:
            _store.pop(old, None)
    return value


def clear() -> None:
    _store.clear()

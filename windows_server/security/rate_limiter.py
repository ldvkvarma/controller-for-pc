"""Lightweight sliding-window rate limiter and connection guard for LAN server."""

from __future__ import annotations

import time
from collections import deque


class SlidingWindowRateLimiter:
    """Allows smooth high-rate input streams while blocking abusive message floods."""

    def __init__(self, *, max_events: int, window_sec: float) -> None:
        self._max_events = max_events
        self._window_sec = window_sec
        self._timestamps: deque[float] = deque()

    def allow(self, now_mono: float | None = None) -> bool:
        """Record an event if under quota; returns False when rate-limited."""
        now = time.monotonic() if now_mono is None else now_mono
        cutoff = now - self._window_sec
        while self._timestamps and self._timestamps[0] < cutoff:
            self._timestamps.popleft()

        if len(self._timestamps) >= self._max_events:
            return False
        self._timestamps.append(now)
        return True

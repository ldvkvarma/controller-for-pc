"""WebSocket client session state and JSON response helpers."""

from __future__ import annotations

import json
import time
import uuid
from dataclasses import dataclass, field
from typing import Any

from websockets.asyncio.server import ServerConnection
from websockets.exceptions import ConnectionClosed


@dataclass(slots=True)
class ClientSession:
    """Tracks connection state, authentication, and heartbeat metrics for one client."""

    websocket: ServerConnection
    remote_ip: str
    session_id: str = field(default_factory=lambda: uuid.uuid4().hex[:12])
    authenticated: bool = False
    device_id: str | None = None
    device_name: str | None = None
    connected_at_mono: float = field(default_factory=time.monotonic)
    last_seen_mono: float = field(default_factory=time.monotonic)
    last_ping_sent_mono: float | None = None
    latency_ms: float | None = None

    def mark_activity(self) -> None:
        self.last_seen_mono = time.monotonic()

    async def send_json(self, payload: dict[str, Any]) -> bool:
        """Serialize and send JSON to the client. Returns False if connection is closed."""
        try:
            await self.websocket.send(json.dumps(payload))
            return True
        except ConnectionClosed:
            return False

    async def send_result(
        self,
        *,
        msg_type: str,
        action: str = "",
        request_id: str | None = None,
        data: dict[str, Any] | None = None,
    ) -> bool:
        body: dict[str, Any] = {"type": msg_type, "ok": True}
        if action:
            body["action"] = action
        if request_id is not None:
            body["id"] = request_id
        if data is not None:
            body["data"] = data
        return await self.send_json(body)

    async def send_error(
        self,
        *,
        code: str,
        message: str,
        request_id: str | None = None,
        msg_type: str = "error",
    ) -> bool:
        body: dict[str, Any] = {
            "type": msg_type,
            "ok": False,
            "error": {"code": code, "message": message},
        }
        if request_id is not None:
            body["id"] = request_id
        return await self.send_json(body)

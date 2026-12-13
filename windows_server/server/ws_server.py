"""Asyncio WebSocket server with pairing auth, heartbeat monitoring, and command routing."""

from __future__ import annotations

import asyncio
import ipaddress
import logging
import socket
import ssl
import time
from collections.abc import Awaitable, Callable
from typing import Any

from websockets.asyncio.server import Server, ServerConnection, serve
from websockets.exceptions import ConnectionClosed

from config.settings import ServerSettings
from network.telemetry import collect_telemetry
from security.pairing import PairingError, PairingManager
from security.rate_limiter import SlidingWindowRateLimiter
from security.validator import (
    MAX_MESSAGE_BYTES,
    CommandEnvelope,
    ValidationError,
    parse_and_validate_message,
)
from server.session import ClientSession

logger = logging.getLogger(__name__)

CommandHandler = Callable[[ClientSession, CommandEnvelope], Awaitable[dict[str, Any] | None]]
EmergencyReleaseCallback = Callable[[str], None]


def _is_private_or_loopback(ip_str: str) -> bool:
    try:
        addr = ipaddress.ip_address(ip_str)
        return addr.is_private or addr.is_loopback
    except ValueError:
        return False


class RemoteControlServer:
    """Core WebSocket server managing authenticated LAN controller sessions."""

    MAX_CONCURRENT_SESSIONS = 5

    def __init__(
        self,
        *,
        settings: ServerSettings,
        pairing_manager: PairingManager,
        ssl_context: ssl.SSLContext | None = None,
        xinput_available: bool = False,
        auth_timeout_sec: float = 10.0,
        max_sessions: int = MAX_CONCURRENT_SESSIONS,
        command_rate_limit: int = 350,
    ) -> None:
        self._settings = settings
        self._pairing = pairing_manager
        self._ssl_context = ssl_context
        self._xinput_available = xinput_available
        self._auth_timeout_sec = auth_timeout_sec
        self._max_sessions = max_sessions
        self._command_rate_limit = command_rate_limit
        self._handlers: dict[str, CommandHandler] = {}
        self._emergency_callbacks: list[EmergencyReleaseCallback] = []
        self._sessions: dict[str, ClientSession] = {}
        self._auth_failures_by_ip: dict[str, SlidingWindowRateLimiter] = {}
        self._ws_server: Server | None = None

    @property
    def active_session_count(self) -> int:
        return len(self._sessions)

    @property
    def authenticated_sessions(self) -> list[ClientSession]:
        return [s for s in self._sessions.values() if s.authenticated]

    @property
    def bound_port(self) -> int:
        if self._ws_server is None or not self._ws_server.sockets:
            return self._settings.ws_port
        return int(self._ws_server.sockets[0].getsockname()[1])

    def register_handler(self, msg_type: str, handler: CommandHandler) -> None:
        """Register an async handler for an authenticated command namespace."""
        self._handlers[msg_type] = handler

    def register_emergency_release(self, callback: EmergencyReleaseCallback) -> None:
        """Register a callback invoked on disconnect/timeout to release held inputs."""
        self._emergency_callbacks.append(callback)

    def _trigger_emergency_release(self, reason: str) -> None:
        for callback in self._emergency_callbacks:
            try:
                callback(reason)
            except Exception as exc:
                logger.exception("Emergency release callback failed (%s): %s", reason, exc)

    async def start(self) -> None:
        """Start listening for local WebSocket connections."""
        self._ws_server = await serve(
            self._handle_connection,
            self._settings.host,
            self._settings.ws_port,
            ssl=self._ssl_context,
            ping_interval=None,
            max_size=MAX_MESSAGE_BYTES,
        )

    async def stop(self) -> None:
        """Close all sessions, release any held inputs, and stop the server."""
        await self.emergency_disconnect_all(reason="server_shutdown")
        if self._ws_server is not None:
            self._ws_server.close()
            await self._ws_server.wait_closed()
            self._ws_server = None

    async def emergency_disconnect_all(self, reason: str = "emergency_disconnect") -> int:
        """Force-close all client connections and release any held inputs."""
        self._trigger_emergency_release(reason)
        sessions = list(self._sessions.values())
        for session in sessions:
            try:
                await session.websocket.close(code=4000, reason=reason)
            except Exception:
                pass
        return len(sessions)

    async def disconnect_device(self, device_id: str, reason: str = "device_revoked") -> int:
        """Close active sessions belonging to a revoked trusted device."""
        targets = [s for s in self._sessions.values() if s.device_id == device_id]
        if targets:
            self._trigger_emergency_release(reason)
        for session in targets:
            try:
                await session.websocket.close(code=4005, reason=reason)
            except Exception:
                pass
        return len(targets)

    async def _handle_connection(self, websocket: ServerConnection) -> None:
        peer = websocket.remote_address
        remote_ip = str(peer[0]) if isinstance(peer, tuple) and peer else ""
        if not _is_private_or_loopback(remote_ip):
            logger.warning("Rejected non-LAN connection from %s", remote_ip)
            await websocket.close(code=4003, reason="Local network connections only")
            return

        if len(self._sessions) >= self._max_sessions:
            logger.warning("Rejected connection from %s: max sessions reached", remote_ip)
            await websocket.close(code=4004, reason="Too many active connections")
            return

        # Disable Nagle's algorithm for minimal mouse/gamepad latency over Wi-Fi
        try:
            sock = websocket.transport.get_extra_info("socket")
            if sock is not None:
                sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        except OSError:
            pass

        session = ClientSession(websocket=websocket, remote_ip=remote_ip)
        rate_limiter = SlidingWindowRateLimiter(
            max_events=self._command_rate_limit,
            window_sec=1.0,
        )
        self._sessions[session.session_id] = session
        logger.info("Client connected: session=%s ip=%s", session.session_id, remote_ip)

        heartbeat_task = asyncio.create_task(
            self._heartbeat_loop(session),
            name=f"heartbeat-{session.session_id}",
        )
        auth_watch_task = asyncio.create_task(
            self._enforce_auth_timeout(session),
            name=f"auth-timeout-{session.session_id}",
        )

        try:
            await session.send_json(
                {
                    "type": "hello",
                    "version": 1,
                    "hostname": socket.gethostname(),
                    "tls": self._ssl_context is not None,
                    "auth_required": True,
                }
            )

            async for raw_message in websocket:
                session.mark_activity()
                if not rate_limiter.allow():
                    await session.send_error(
                        code="RATE_LIMITED",
                        message="Command rate limit exceeded.",
                    )
                    continue
                await self._process_raw_message(session, raw_message)
        except ConnectionClosed:
            pass
        except Exception as exc:
            logger.exception("Unhandled error in session %s: %s", session.session_id, exc)
        finally:
            auth_watch_task.cancel()
            heartbeat_task.cancel()
            was_authenticated = session.authenticated
            self._sessions.pop(session.session_id, None)
            if was_authenticated and not self.authenticated_sessions:
                self._trigger_emergency_release("client_disconnected")
            logger.info("Client disconnected: session=%s ip=%s", session.session_id, remote_ip)

    async def _enforce_auth_timeout(self, session: ClientSession) -> None:
        try:
            await asyncio.sleep(self._auth_timeout_sec)
            if not session.authenticated:
                await session.send_error(
                    code="AUTH_TIMEOUT",
                    message="Authentication was not completed in time.",
                )
                await session.websocket.close(code=4001, reason="Authentication timeout")
        except asyncio.CancelledError:
            return

    async def _heartbeat_loop(self, session: ClientSession) -> None:
        try:
            while True:
                await asyncio.sleep(self._settings.heartbeat_interval_sec)
                idle_sec = time.monotonic() - session.last_seen_mono
                if idle_sec > self._settings.heartbeat_timeout_sec:
                    logger.warning("Heartbeat timeout for session %s", session.session_id)
                    if session.authenticated:
                        self._trigger_emergency_release("heartbeat_timeout")
                    await session.websocket.close(code=4002, reason="Heartbeat timeout")
                    return

                session.last_ping_sent_mono = time.monotonic()
                sent = await session.send_json(
                    {"type": "ping", "ts": int(time.time() * 1000)}
                )
                if not sent:
                    return
        except asyncio.CancelledError:
            return

    async def _process_raw_message(self, session: ClientSession, raw_message: str | bytes) -> None:
        try:
            envelope = parse_and_validate_message(
                raw_message,
                authenticated=session.authenticated,
            )
        except ValidationError as exc:
            await session.send_error(code=exc.code, message=exc.message)
            return

        msg_type = envelope.msg_type
        if msg_type == "ping":
            await session.send_json(
                {
                    "type": "pong",
                    "id": envelope.request_id,
                    "ts": envelope.payload.get("ts"),
                }
            )
            return

        if msg_type == "pong":
            if session.last_ping_sent_mono is not None:
                session.latency_ms = round(
                    (time.monotonic() - session.last_ping_sent_mono) * 1000.0,
                    2,
                )
            return

        if msg_type == "pair":
            await self._handle_pair(session, envelope)
            return

        if msg_type == "auth":
            await self._handle_auth(session, envelope)
            return

        if msg_type == "telemetry":
            await session.send_result(
                msg_type="telemetry",
                action=envelope.action or "get",
                request_id=envelope.request_id,
                data={
                    **collect_telemetry(xinput_available=self._xinput_available),
                    "latency_ms": session.latency_ms,
                },
            )
            return

        if msg_type == "emergency_release":
            self._trigger_emergency_release("client_emergency_release")
            await session.send_result(
                msg_type="emergency_release",
                request_id=envelope.request_id,
                data={"released": True},
            )
            return

        if msg_type == "emergency_disconnect":
            await session.send_result(
                msg_type="emergency_disconnect",
                request_id=envelope.request_id,
                data={"disconnecting": True},
            )
            await self.emergency_disconnect_all(reason="client_emergency_disconnect")
            return

        handler = self._handlers.get(msg_type)
        if handler is None:
            await session.send_error(
                code="NOT_IMPLEMENTED",
                message=f"Handler for '{msg_type}' is not enabled in this phase.",
                request_id=envelope.request_id,
            )
            return

        try:
            result_data = await handler(session, envelope)
            await session.send_result(
                msg_type=msg_type,
                action=envelope.action,
                request_id=envelope.request_id,
                data=result_data,
            )
        except ValidationError as exc:
            await session.send_error(
                code=exc.code,
                message=exc.message,
                request_id=envelope.request_id,
            )
        except Exception as exc:
            logger.exception("Command handler error (%s.%s): %s", msg_type, envelope.action, exc)
            await session.send_error(
                code="COMMAND_FAILED",
                message="Failed to execute command on Windows host.",
                request_id=envelope.request_id,
            )

    async def _handle_pair(self, session: ClientSession, envelope: CommandEnvelope) -> None:
        pin = envelope.payload.get("pin")
        device_name = envelope.payload.get("device_name", "Android Device")
        device_id = envelope.payload.get("device_id")

        if not isinstance(pin, str) or not pin.strip():
            await session.send_error(
                code="INVALID_PIN_FORMAT",
                message="Field 'payload.pin' must be a 6-digit string.",
                request_id=envelope.request_id,
                msg_type="pair_result",
            )
            return

        if not isinstance(device_name, str):
            device_name = "Android Device"

        if device_id is not None and not isinstance(device_id, str):
            device_id = None

        try:
            assigned_id, token = await asyncio.to_thread(
                self._pairing.pair_device,
                pin=pin,
                device_name=device_name,
                device_id=device_id,
            )
        except PairingError as exc:
            await session.send_error(
                code=exc.code,
                message=exc.message,
                request_id=envelope.request_id,
                msg_type="pair_result",
            )
            return

        session.authenticated = True
        session.device_id = assigned_id
        session.device_name = device_name.strip()[:64] or "Android Device"
        logger.info("Paired device: id=%s name=%s", assigned_id, session.device_name)

        await session.send_result(
            msg_type="pair_result",
            request_id=envelope.request_id,
            data={
                "device_id": assigned_id,
                "device_token": token,
                "hostname": socket.gethostname(),
            },
        )

    async def _handle_auth(self, session: ClientSession, envelope: CommandEnvelope) -> None:
        limiter = self._auth_failures_by_ip.setdefault(
            session.remote_ip,
            SlidingWindowRateLimiter(max_events=10, window_sec=60.0),
        )
        device_id = envelope.payload.get("device_id")
        token = envelope.payload.get("device_token")

        if not isinstance(device_id, str) or not isinstance(token, str) or not device_id or not token:
            await session.send_error(
                code="INVALID_CREDENTIALS",
                message="Fields 'payload.device_id' and 'payload.device_token' are required.",
                request_id=envelope.request_id,
                msg_type="auth_result",
            )
            return

        try:
            record = await asyncio.to_thread(
                self._pairing.verify_device_token,
                device_id,
                token,
            )
        except PairingError as exc:
            if not limiter.allow():
                await session.send_error(
                    code="AUTH_RATE_LIMITED",
                    message="Too many invalid token attempts. Try again in a minute.",
                    request_id=envelope.request_id,
                    msg_type="auth_result",
                )
                await session.websocket.close(code=4006, reason="Auth rate limited")
                return
            await session.send_error(
                code=exc.code,
                message=exc.message,
                request_id=envelope.request_id,
                msg_type="auth_result",
            )
            return

        session.authenticated = True
        session.device_id = record.device_id
        session.device_name = record.device_name
        logger.info("Authenticated trusted device: id=%s name=%s", record.device_id, record.device_name)

        await session.send_result(
            msg_type="auth_result",
            request_id=envelope.request_id,
            data={
                "device_id": record.device_id,
                "device_name": record.device_name,
                "hostname": socket.gethostname(),
            },
        )

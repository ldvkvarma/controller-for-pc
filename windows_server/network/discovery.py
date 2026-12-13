"""Local-network UDP discovery responder for automatic phone-to-PC pairing."""

from __future__ import annotations

import asyncio
import ipaddress
import json
import logging
import socket
from collections.abc import Callable

from network.telemetry import get_local_ipv4_addresses

logger = logging.getLogger(__name__)

MAX_DISCOVERY_PACKET_BYTES = 1024


def _is_local_or_private_ip(host: str) -> bool:
    try:
        addr = ipaddress.ip_address(host)
        return addr.is_private or addr.is_loopback
    except ValueError:
        return False


class _DiscoveryProtocol(asyncio.DatagramProtocol):
    def __init__(
        self,
        *,
        ws_port: int,
        use_tls: bool,
        cert_fingerprint: str,
        pairing_active_cb: Callable[[], bool],
    ) -> None:
        self._ws_port = ws_port
        self._use_tls = use_tls
        self._cert_fingerprint = cert_fingerprint
        self._pairing_active_cb = pairing_active_cb
        self._transport: asyncio.DatagramTransport | None = None

    def connection_made(self, transport: asyncio.BaseTransport) -> None:
        self._transport = transport  # type: ignore[assignment]

    def datagram_received(self, data: bytes, addr: tuple[str, int]) -> None:
        if self._transport is None or len(data) > MAX_DISCOVERY_PACKET_BYTES:
            return

        peer_ip = addr[0]
        if not _is_local_or_private_ip(peer_ip):
            return

        try:
            message = json.loads(data.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            return

        if not isinstance(message, dict) or message.get("type") != "pcrc_discover":
            return

        offer = {
            "type": "pcrc_offer",
            "version": 1,
            "hostname": socket.gethostname(),
            "lan_ips": get_local_ipv4_addresses(),
            "ws_port": self._ws_port,
            "tls": self._use_tls,
            "cert_fingerprint": self._cert_fingerprint,
            "pairing_active": self._pairing_active_cb(),
        }
        try:
            self._transport.sendto(json.dumps(offer).encode("utf-8"), addr)
        except OSError as exc:
            logger.debug("Failed to send discovery offer to %s: %s", addr, exc)


class DiscoveryServer:
    """Asyncio UDP responder that advertises this Windows PC on the local LAN."""

    def __init__(
        self,
        *,
        host: str,
        port: int,
        ws_port: int,
        use_tls: bool,
        cert_fingerprint: str,
        pairing_active_cb: Callable[[], bool],
    ) -> None:
        self._host = host
        self._port = port
        self._ws_port = ws_port
        self._use_tls = use_tls
        self._cert_fingerprint = cert_fingerprint
        self._pairing_active_cb = pairing_active_cb
        self._transport: asyncio.DatagramTransport | None = None

    @property
    def bound_port(self) -> int:
        if self._transport is None:
            return self._port
        sockname = self._transport.get_extra_info("sockname")
        return int(sockname[1]) if sockname else self._port

    async def start(self) -> None:
        """Bind UDP socket and begin listening for local discovery probes."""
        loop = asyncio.get_running_loop()
        transport, _ = await loop.create_datagram_endpoint(
            lambda: _DiscoveryProtocol(
                ws_port=self._ws_port,
                use_tls=self._use_tls,
                cert_fingerprint=self._cert_fingerprint,
                pairing_active_cb=self._pairing_active_cb,
            ),
            local_addr=(self._host, self._port),
            allow_broadcast=True,
        )
        self._transport = transport

    def stop(self) -> None:
        """Close the UDP discovery socket."""
        if self._transport is not None:
            self._transport.close()
            self._transport = None

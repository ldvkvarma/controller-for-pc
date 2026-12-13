"""Low-CPU Windows system and LAN telemetry collector."""

from __future__ import annotations

import ipaddress
import platform
import socket
import time
from typing import Any

import psutil

_SERVER_START_MONO = time.monotonic()


def get_local_ipv4_addresses() -> list[str]:
    """Return non-loopback, non-link-local IPv4 addresses assigned to this PC."""
    addresses: list[str] = []
    try:
        hostname = socket.gethostname()
        for info in socket.getaddrinfo(hostname, None, socket.AF_INET):
            ip_str = str(info[4][0])
            ip_obj = ipaddress.IPv4Address(ip_str)
            if not ip_obj.is_loopback and not ip_obj.is_link_local and ip_str not in addresses:
                addresses.append(ip_str)
    except OSError:
        pass
    return addresses


def collect_telemetry(*, xinput_available: bool = False) -> dict[str, Any]:
    """Collect lightweight Windows system telemetry for the mobile dashboard."""
    battery_data: dict[str, Any] | None = None
    try:
        battery = psutil.sensors_battery()
        if battery is not None:
            battery_data = {
                "percent": round(float(battery.percent), 1),
                "power_plugged": bool(battery.power_plugged),
                "secs_left": None if battery.secsleft < 0 else int(battery.secsleft),
            }
    except Exception:
        battery_data = None

    mem = psutil.virtual_memory()
    return {
        "hostname": socket.gethostname(),
        "os": f"{platform.system()} {platform.release()}",
        "lan_ips": get_local_ipv4_addresses(),
        "cpu_percent": round(float(psutil.cpu_percent(interval=None)), 1),
        "memory_percent": round(float(mem.percent), 1),
        "battery": battery_data,
        "xinput_available": xinput_available,
        "uptime_sec": int(time.monotonic() - _SERVER_START_MONO),
    }

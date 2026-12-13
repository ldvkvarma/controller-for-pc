"""Phase 1 environment and dependency verification utility for Windows Server."""

from __future__ import annotations

import importlib
import importlib.metadata
import importlib.util
import ipaddress
import platform
import socket
import subprocess
import sys
from pathlib import Path

# Allow running directly as `python utils/env_check.py` from windows_server/
_SERVER_ROOT = Path(__file__).resolve().parent.parent
if str(_SERVER_ROOT) not in sys.path:
    sys.path.insert(0, str(_SERVER_ROOT))

from config.settings import ServerSettings  # noqa: E402

REQUIRED_PACKAGES: tuple[tuple[str, str], ...] = (
    ("websockets", "WebSocket transport server"),
    ("pyautogui", "Mouse & keyboard input layer"),
    ("vgamepad", "Virtual Xbox 360 / XInput gamepad wrapper"),
    ("cryptography", "TLS certificate & pairing security"),
    ("psutil", "System & battery telemetry"),
)


def get_local_ipv4_addresses() -> list[str]:
    """Return non-loopback local IPv4 addresses without requiring internet access."""
    found: list[str] = []
    try:
        hostname = socket.gethostname()
        for info in socket.getaddrinfo(hostname, None, socket.AF_INET):
            ip_str = str(info[4][0])
            ip_obj = ipaddress.IPv4Address(ip_str)
            if not ip_obj.is_loopback and not ip_obj.is_link_local and ip_str not in found:
                found.append(ip_str)
    except OSError:
        pass
    return found


def check_vigembus_driver() -> tuple[bool, str]:
    """Check whether the ViGEmBus virtual gamepad kernel driver is installed on Windows."""
    if platform.system() != "Windows":
        return False, "ViGEmBus is only supported on Windows."

    try:
        result = subprocess.run(
            ["sc", "query", "ViGEmBus"],
            capture_output=True,
            text=True,
            timeout=5,
            check=False,
        )
        output = (result.stdout or "") + (result.stderr or "")
        if result.returncode == 0 and "SERVICE_NAME: ViGEmBus" in output:
            state_line = next(
                (line.strip() for line in output.splitlines() if "STATE" in line),
                "Detected",
            )
            return True, f"Installed ({state_line})"
        return False, "Not detected. Install ViGEmBus driver (v1.22.0) for Xbox XInput mode."
    except OSError as exc:
        return False, f"Unable to query ViGEmBus service: {exc}"


def run_environment_check() -> int:
    """Run all Phase 1 checks and print a structured diagnostic summary."""
    print("=== PC Remote Controller - Phase 1 Environment Check ===")
    print(f"Python Version : {sys.version.split()[0]}")
    print(f"Operating Sys  : {platform.system()} {platform.release()} ({platform.machine()})")

    py_ok = sys.version_info >= (3, 10)
    print(f"Python >= 3.10 : {'OK' if py_ok else 'FAIL (upgrade to Python 3.10+)'}")

    settings = ServerSettings.load(_SERVER_ROOT)
    print(
        f"Config Loaded  : WS={settings.host}:{settings.ws_port}, "
        f"Discovery UDP={settings.discovery_port}, TLS={settings.use_tls}"
    )

    local_ips = get_local_ipv4_addresses()
    print(f"Local LAN IPs  : {', '.join(local_ips) if local_ips else 'None detected'}")

    print("\n--- Python Dependencies ---")
    missing_count = 0
    for module_name, purpose in REQUIRED_PACKAGES:
        spec = importlib.util.find_spec(module_name)
        if spec is None:
            missing_count += 1
            print(f"[MISSING] {module_name:<14} - {purpose}")
            continue

        dist_name = "PyAutoGUI" if module_name == "pyautogui" else module_name
        try:
            version = importlib.metadata.version(dist_name)
        except importlib.metadata.PackageNotFoundError:
            version = "installed"

        try:
            mod = importlib.import_module(module_name)
            version = getattr(mod, "__version__", version)
            print(f"[OK]      {module_name:<14} ({version}) - {purpose}")
        except Exception as exc:
            # vgamepad connects to ViGEmBus at import time and raises VIGEM_ERROR_BUS_ACCESS_FAILED
            # when the kernel driver is not installed yet.
            print(f"[OK]      {module_name:<14} ({version}) - {purpose} [runtime init warning: {exc}]")

    print("\n--- Windows Virtual Gamepad Driver ---")
    vigem_ok, vigem_msg = check_vigembus_driver()
    status_label = "[OK]" if vigem_ok else "[WARN]"
    print(f"{status_label:<9} ViGEmBus Driver: {vigem_msg}")

    if not py_ok or missing_count > 0:
        print("\nResult: Action required. Install missing dependencies via:")
        print("  pip install -r requirements.txt")
        return 1

    print("\nResult: Phase 1 Python environment is ready.")
    return 0


if __name__ == "__main__":
    raise SystemExit(run_environment_check())

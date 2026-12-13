"""Main entrypoint for the PC Remote Controller Windows server."""

from __future__ import annotations

import asyncio
import errno
import logging
import socket
import sys
import threading
from pathlib import Path

from config.settings import ServerSettings
from gamepad.gamepad_router import GamepadRouter
from gamepad.xinput_controller import XInputGamepadController
from input.keyboard_controller import KeyboardController
from input.media_controller import MediaController
from input.mouse_controller import MouseController
from input.system_controller import SystemController
from network.discovery import DiscoveryServer
from network.telemetry import get_local_ipv4_addresses
from security.pairing import PairingManager
from security.tls_manager import TLSManager
from server.ws_server import RemoteControlServer


def _configure_logging(log_file: Path | None = None) -> None:
    handlers: list[logging.Handler] = [logging.StreamHandler()]
    if log_file is not None:
        try:
            log_file.parent.mkdir(parents=True, exist_ok=True)
            handlers.append(logging.FileHandler(log_file, encoding="utf-8"))
        except OSError:
            pass
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
        datefmt="%H:%M:%S",
        handlers=handlers,
        force=True,
    )


def _print_banner(
    *,
    settings: ServerSettings,
    lan_ips: list[str],
    fingerprint: str,
    pin: str,
    pin_ttl: int,
    xinput_status: str,
) -> None:
    scheme = "wss" if settings.use_tls else "ws"
    primary_ip = lan_ips[0] if lan_ips else "127.0.0.1"
    print("\n============================================================", flush=True)
    print("  PC Remote Controller - Windows Server", flush=True)
    print("============================================================", flush=True)
    print(f"  PC Hostname      : {socket.gethostname()}", flush=True)
    print(f"  LAN IPv4(s)      : {', '.join(lan_ips) if lan_ips else 'None detected'}", flush=True)
    print(f"  WebSocket URL    : {scheme}://{primary_ip}:{settings.ws_port}", flush=True)
    print(f"  Discovery UDP    : 0.0.0.0:{settings.discovery_port}", flush=True)
    if settings.use_tls:
        print(f"  TLS SHA-256 Pin  : {fingerprint}", flush=True)
    print(f"  Xbox XInput      : {xinput_status}", flush=True)
    print(f"  Pairing PIN      : {pin}  (valid for {pin_ttl}s)", flush=True)
    print("------------------------------------------------------------", flush=True)
    print("  Console commands : pin | devices | revoke <id> | disconnect | status | quit", flush=True)
    print("============================================================\n", flush=True)


def _console_command_loop(
    loop: asyncio.AbstractEventLoop,
    stop_event: asyncio.Event,
    pairing: PairingManager,
    ws_server: RemoteControlServer,
) -> None:
    """Interactive operator console for PIN rotation and device management."""
    while not stop_event.is_set():
        try:
            raw = input("pcrc> ").strip()
        except (EOFError, KeyboardInterrupt):
            loop.call_soon_threadsafe(stop_event.set)
            return

        if not raw:
            continue

        parts = raw.split(maxsplit=1)
        cmd = parts[0].lower()
        arg = parts[1].strip() if len(parts) > 1 else ""

        if cmd == "pin":
            pin, ttl = pairing.generate_pin()
            print(f"New Pairing PIN: {pin} (valid for {ttl}s)")
        elif cmd == "devices":
            devices = pairing.list_devices()
            if not devices:
                print("No paired trusted devices.")
            else:
                for dev in devices:
                    print(f" - {dev['device_id']} | {dev['device_name']}")
        elif cmd == "revoke":
            if not arg:
                print("Usage: revoke <device_id>")
            elif pairing.revoke_device(arg):
                future = asyncio.run_coroutine_threadsafe(
                    ws_server.disconnect_device(arg, "device_revoked"),
                    loop,
                )
                closed = future.result(timeout=5)
                print(f"Revoked device {arg} ({closed} active session(s) closed).")
            else:
                print(f"Device {arg} not found.")
        elif cmd == "disconnect":
            future = asyncio.run_coroutine_threadsafe(
                ws_server.emergency_disconnect_all("console_emergency_disconnect"),
                loop,
            )
            count = future.result(timeout=5)
            print(f"Emergency disconnect executed ({count} session(s) closed).")
        elif cmd == "status":
            print(
                f"Active connections: {ws_server.active_session_count}, "
                f"Authenticated: {len(ws_server.authenticated_sessions)}"
            )
        elif cmd in {"quit", "exit"}:
            loop.call_soon_threadsafe(stop_event.set)
            return
        else:
            print("Commands: pin | devices | revoke <id> | disconnect | status | quit")


async def run_server() -> None:
    """Start UDP discovery + WebSocket server and run until shutdown."""
    settings = ServerSettings.load()
    settings.ensure_runtime_dirs()
    _configure_logging(settings.data_dir / "server.log")

    lan_ips = get_local_ipv4_addresses()
    ssl_context = None
    fingerprint = "NONE"

    if settings.use_tls:
        tls_manager = TLSManager(settings.certs_dir)
        tls_manager.ensure_certificate(lan_ips)
        ssl_context = tls_manager.build_server_ssl_context()
        fingerprint = tls_manager.get_fingerprint_sha256()

    pairing_manager = PairingManager(
        store_path=settings.trusted_devices_file,
        pin_ttl_sec=settings.pin_ttl_sec,
    )
    pin, ttl = pairing_manager.generate_pin()

    discovery_server = DiscoveryServer(
        host=settings.host,
        port=settings.discovery_port,
        ws_port=settings.ws_port,
        use_tls=settings.use_tls,
        cert_fingerprint=fingerprint,
        pairing_active_cb=pairing_manager.has_active_pin,
    )
    xinput_controller = XInputGamepadController(enabled=settings.enable_xinput)
    ws_server = RemoteControlServer(
        settings=settings,
        pairing_manager=pairing_manager,
        ssl_context=ssl_context,
        xinput_available=xinput_controller.available,
    )
    mouse_controller = MouseController()
    keyboard_controller = KeyboardController()
    gamepad_router = GamepadRouter(xinput_backend=xinput_controller)
    media_controller = MediaController()
    system_controller = SystemController(data_dir=settings.data_dir)
    ws_server.register_handler("mouse", mouse_controller.handle_command)
    ws_server.register_handler("keyboard", keyboard_controller.handle_command)
    ws_server.register_handler("gamepad", gamepad_router.handle_command)
    ws_server.register_handler("media", media_controller.handle_command)
    ws_server.register_handler("system", system_controller.handle_command)
    ws_server.register_emergency_release(mouse_controller.release_all)
    ws_server.register_emergency_release(keyboard_controller.release_all)
    ws_server.register_emergency_release(gamepad_router.release_all)

    await discovery_server.start()
    await ws_server.start()

    _print_banner(
        settings=settings,
        lan_ips=lan_ips,
        fingerprint=fingerprint,
        pin=pin,
        pin_ttl=ttl,
        xinput_status=xinput_controller.status_reason,
    )

    stop_event = asyncio.Event()
    loop = asyncio.get_running_loop()

    if sys.stdin and sys.stdin.isatty():
        console_thread = threading.Thread(
            target=_console_command_loop,
            args=(loop, stop_event, pairing_manager, ws_server),
            daemon=True,
        )
        console_thread.start()

    try:
        await stop_event.wait()
    except asyncio.CancelledError:
        pass
    finally:
        discovery_server.stop()
        await ws_server.stop()
        xinput_controller.close()
        logging.getLogger(__name__).info("Windows server stopped cleanly.")


def _pause_if_frozen() -> None:
    if getattr(sys, "frozen", False) and sys.stdin and sys.stdin.isatty():
        try:
            input("\nPress Enter to close...")
        except (EOFError, KeyboardInterrupt):
            pass


def main() -> int:
    try:
        asyncio.run(run_server())
    except KeyboardInterrupt:
        pass
    except OSError as exc:
        if exc.errno in {errno.EADDRINUSE, 10048}:
            print(
                "\n[ERROR] Port 8765 or 47821 is already in use.\n"
                "Another instance of Controller Server (or python main.py) is already running.\n"
                "Close the existing server window first, then try again.",
                flush=True,
            )
        else:
            logging.exception("Server OS error: %s", exc)
        _pause_if_frozen()
        return 1
    except Exception as exc:
        logging.exception("Fatal server error: %s", exc)
        _pause_if_frozen()
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

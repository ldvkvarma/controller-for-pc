"""Phase 10 security hardening and performance benchmark tests."""

from __future__ import annotations

import asyncio
import json
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import MagicMock

from websockets.asyncio.client import connect
from websockets.exceptions import ConnectionClosed

_SERVER_ROOT = Path(__file__).resolve().parent.parent
if str(_SERVER_ROOT) not in sys.path:
    sys.path.insert(0, str(_SERVER_ROOT))

from config.settings import ServerSettings  # noqa: E402
from gamepad.gamepad_router import GamepadRouter  # noqa: E402
from gamepad.wasd_mapper import WasdGamepadMapper  # noqa: E402
from input.mouse_controller import MouseController  # noqa: E402
from security.pairing import PairingManager  # noqa: E402
from security.rate_limiter import SlidingWindowRateLimiter  # noqa: E402
from security.validator import parse_and_validate_message  # noqa: E402
from server.ws_server import RemoteControlServer  # noqa: E402


def _make_settings(tmp: Path) -> ServerSettings:
    return ServerSettings(
        host="127.0.0.1",
        ws_port=0,
        discovery_port=0,
        heartbeat_interval_sec=5.0,
        heartbeat_timeout_sec=15.0,
        pin_ttl_sec=120,
        use_tls=False,
        default_mouse_sensitivity=1.5,
        enable_xinput=False,
        base_dir=tmp,
        data_dir=tmp / "data",
        certs_dir=tmp / "data" / "certs",
        trusted_devices_file=tmp / "data" / "trusted_devices.json",
    )


class _NoOpMouseBackend:
    def move_rel(self, dx: int, dy: int) -> None:
        pass

    def click(self, button: str, clicks: int) -> None:
        pass

    def mouse_down(self, button: str) -> None:
        pass

    def mouse_up(self, button: str) -> None:
        pass

    def scroll_vertical(self, amount: int) -> None:
        pass

    def scroll_horizontal(self, amount: int) -> None:
        pass


class _NoOpScanBackend:
    def key_down(self, key_name: str) -> None:
        pass

    def key_up(self, key_name: str) -> None:
        pass

    def mouse_move(self, dx: int, dy: int) -> None:
        pass


class TestPhase10SecurityAndPerformance(unittest.IsolatedAsyncioTestCase):
    def test_sliding_window_rate_limiter(self) -> None:
        limiter = SlidingWindowRateLimiter(max_events=3, window_sec=1.0)
        self.assertTrue(limiter.allow(now_mono=10.0))
        self.assertTrue(limiter.allow(now_mono=10.1))
        self.assertTrue(limiter.allow(now_mono=10.2))
        self.assertFalse(limiter.allow(now_mono=10.3))
        self.assertTrue(limiter.allow(now_mono=11.1))

    async def test_rate_limit_session_cap_and_live_revoke(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            settings = _make_settings(Path(tmp))
            settings.ensure_runtime_dirs()
            pairing = PairingManager(settings.trusted_devices_file, pin_ttl_sec=120)
            pin, _ = pairing.generate_pin()

            server = RemoteControlServer(
                settings=settings,
                pairing_manager=pairing,
                ssl_context=None,
                max_sessions=1,
                command_rate_limit=8,
            )
            release_events: list[str] = []
            server.register_emergency_release(release_events.append)

            await server.start()
            try:
                uri = f"ws://127.0.0.1:{server.bound_port}"
                async with connect(uri) as ws1:
                    await ws1.recv()  # hello

                    # 2nd concurrent connection must be rejected (max_sessions=1)
                    try:
                        async with connect(uri) as ws2:
                            await ws2.recv()
                        self.fail("Expected second connection to be rejected")
                    except ConnectionClosed as exc:
                        self.assertEqual(exc.rcvd.code if exc.rcvd else None, 4004)

                    # Pair first session
                    await ws1.send(
                        json.dumps(
                            {
                                "id": "p1",
                                "type": "pair",
                                "payload": {"pin": pin, "device_name": "Android Phone"},
                            }
                        )
                    )
                    pair_res = json.loads(await ws1.recv())
                    device_id = pair_res["data"]["device_id"]

                    # Flood beyond command_rate_limit=8
                    saw_rate_limit = False
                    for idx in range(15):
                        await ws1.send(json.dumps({"id": f"r{idx}", "type": "ping"}))
                    for _ in range(15):
                        reply = json.loads(await ws1.recv())
                        if reply.get("type") == "error" and reply["error"]["code"] == "RATE_LIMITED":
                            saw_rate_limit = True
                            break
                    self.assertTrue(saw_rate_limit)

                    # Live revoke closes active session and fires emergency release
                    closed_count = await server.disconnect_device(device_id)
                    self.assertEqual(closed_count, 1)
                    await asyncio.sleep(0.05)
                    self.assertIn("device_revoked", release_events)
            finally:
                await server.stop()

    async def test_validation_and_dispatch_throughput_benchmark(self) -> None:
        mouse = MouseController(backend=_NoOpMouseBackend())
        gamepad = GamepadRouter(wasd_mapper=WasdGamepadMapper(backend=_NoOpScanBackend()))
        session = MagicMock()

        raw_move = '{"type":"mouse","action":"move","payload":{"dx":2.5,"dy":-1.5}}'
        raw_stick = '{"type":"gamepad","action":"state","payload":{"lx":0.8,"ly":0.6}}'

        start = time.perf_counter()
        for _ in range(500):
            env_m = parse_and_validate_message(raw_move, authenticated=True)
            await mouse.handle_command(session, env_m)
            env_g = parse_and_validate_message(raw_stick, authenticated=True)
            await gamepad.handle_command(session, env_g)
        elapsed = time.perf_counter() - start

        # 1,000 validated commands should complete well under 0.25s
        self.assertLess(elapsed, 0.25)


if __name__ == "__main__":
    unittest.main(verbosity=2)

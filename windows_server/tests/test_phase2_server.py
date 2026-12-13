"""Phase 2 integration and unit tests for the Windows Python server."""

from __future__ import annotations

import asyncio
import json
import ssl
import sys
import tempfile
import unittest
from pathlib import Path

from websockets.asyncio.client import connect

_SERVER_ROOT = Path(__file__).resolve().parent.parent
if str(_SERVER_ROOT) not in sys.path:
    sys.path.insert(0, str(_SERVER_ROOT))

from config.settings import ServerSettings  # noqa: E402
from network.discovery import DiscoveryServer  # noqa: E402
from security.pairing import PairingError, PairingManager  # noqa: E402
from security.tls_manager import TLSManager  # noqa: E402
from security.validator import MAX_MESSAGE_BYTES, ValidationError, parse_and_validate_message  # noqa: E402
from server.ws_server import RemoteControlServer  # noqa: E402


def _make_test_settings(tmp_dir: Path) -> ServerSettings:
    return ServerSettings(
        host="127.0.0.1",
        ws_port=0,
        discovery_port=0,
        heartbeat_interval_sec=5.0,
        heartbeat_timeout_sec=15.0,
        pin_ttl_sec=120,
        use_tls=True,
        default_mouse_sensitivity=1.5,
        enable_xinput=False,
        base_dir=tmp_dir,
        data_dir=tmp_dir / "data",
        certs_dir=tmp_dir / "data" / "certs",
        trusted_devices_file=tmp_dir / "data" / "trusted_devices.json",
    )


class TestSecurityModules(unittest.TestCase):
    def test_tls_manager_creates_and_reuses_cert(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tls = TLSManager(Path(tmp) / "certs")
            cert1, key1 = tls.ensure_certificate(["127.0.0.1"])
            fp1 = tls.get_fingerprint_sha256()
            self.assertTrue(cert1.is_file())
            self.assertTrue(key1.is_file())
            self.assertEqual(len(fp1), 64)

            ctx = tls.build_server_ssl_context()
            self.assertIsInstance(ctx, ssl.SSLContext)

            tls.ensure_certificate(["127.0.0.1"])
            self.assertEqual(tls.get_fingerprint_sha256(), fp1)

    def test_pairing_lifecycle_lockout_and_persistence(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            store = Path(tmp) / "trusted_devices.json"
            pm = PairingManager(store_path=store, pin_ttl_sec=120)
            pin, _ = pm.generate_pin()
            self.assertEqual(len(pin), 6)

            for _ in range(4):
                with self.assertRaises(PairingError) as ctx:
                    pm.pair_device("000000" if pin != "000000" else "999999", "Android Phone")
                self.assertEqual(ctx.exception.code, "INVALID_PIN")

            with self.assertRaises(PairingError) as lock_ctx:
                pm.pair_device("000000" if pin != "000000" else "999999", "Android Phone")
            self.assertEqual(lock_ctx.exception.code, "PAIR_LOCKED")

            pin2, _ = pm.generate_pin()
            device_id, token = pm.pair_device(pin2, "Android Phone")
            self.assertTrue(device_id.startswith("dev_"))
            self.assertGreater(len(token), 20)

            # Reload from disk to verify persistence without plaintext tokens
            pm_reloaded = PairingManager(store_path=store, pin_ttl_sec=120)
            verified = pm_reloaded.verify_device_token(device_id, token)
            self.assertEqual(verified.device_name, "Android Phone")

            with self.assertRaises(PairingError) as bad_tok:
                pm_reloaded.verify_device_token(device_id, "wrong-token")
            self.assertEqual(bad_tok.exception.code, "INVALID_TOKEN")

            self.assertTrue(pm_reloaded.revoke_device(device_id))
            self.assertEqual(pm_reloaded.list_devices(), [])

    def test_validator_rejects_unauthenticated_and_malformed(self) -> None:
        with self.assertRaises(ValidationError) as unauth:
            parse_and_validate_message('{"type":"mouse","action":"move"}', authenticated=False)
        self.assertEqual(unauth.exception.code, "AUTH_REQUIRED")

        with self.assertRaises(ValidationError) as binary:
            parse_and_validate_message(b"\x00\x01", authenticated=True)
        self.assertEqual(binary.exception.code, "BINARY_NOT_SUPPORTED")

        with self.assertRaises(ValidationError) as big:
            parse_and_validate_message("x" * (MAX_MESSAGE_BYTES + 1), authenticated=True)
        self.assertEqual(big.exception.code, "PAYLOAD_TOO_LARGE")

        env = parse_and_validate_message(
            '{"id":"1","type":"mouse","action":"move","payload":{"dx":4,"dy":-2}}',
            authenticated=True,
        )
        self.assertEqual(env.msg_type, "mouse")
        self.assertEqual(env.action, "move")
        self.assertEqual(env.payload["dx"], 4)


class TestDiscoveryAndWebSocketServer(unittest.IsolatedAsyncioTestCase):
    async def test_udp_discovery_offer(self) -> None:
        discovery = DiscoveryServer(
            host="127.0.0.1",
            port=0,
            ws_port=8765,
            use_tls=True,
            cert_fingerprint="ABCD" * 16,
            pairing_active_cb=lambda: True,
        )
        await discovery.start()
        try:
            loop = asyncio.get_running_loop()
            response_future: asyncio.Future[bytes] = loop.create_future()

            class _ProbeClient(asyncio.DatagramProtocol):
                def datagram_received(self, data: bytes, addr: tuple[str, int]) -> None:
                    if not response_future.done():
                        response_future.set_result(data)

            transport, _ = await loop.create_datagram_endpoint(
                _ProbeClient,
                local_addr=("127.0.0.1", 0),
            )
            try:
                probe = json.dumps({"type": "pcrc_discover", "version": 1}).encode("utf-8")
                transport.sendto(probe, ("127.0.0.1", discovery.bound_port))
                raw_resp = await asyncio.wait_for(response_future, timeout=2.0)
            finally:
                transport.close()

            offer = json.loads(raw_resp.decode("utf-8"))
            self.assertEqual(offer["type"], "pcrc_offer")
            self.assertEqual(offer["ws_port"], 8765)
            self.assertTrue(offer["tls"])
            self.assertTrue(offer["pairing_active"])
        finally:
            discovery.stop()

    async def test_wss_pair_auth_telemetry_and_emergency_release(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            settings = _make_test_settings(Path(tmp))
            settings.ensure_runtime_dirs()

            tls = TLSManager(settings.certs_dir)
            tls.ensure_certificate(["127.0.0.1"])
            ssl_ctx = tls.build_server_ssl_context()

            pairing = PairingManager(settings.trusted_devices_file, pin_ttl_sec=120)
            pin, _ = pairing.generate_pin()

            server = RemoteControlServer(
                settings=settings,
                pairing_manager=pairing,
                ssl_context=ssl_ctx,
                xinput_available=False,
            )
            release_reasons: list[str] = []
            server.register_emergency_release(release_reasons.append)

            await server.start()
            try:
                client_ssl = ssl.create_default_context(cafile=str(tls.cert_path))
                client_ssl.check_hostname = False
                uri = f"wss://127.0.0.1:{server.bound_port}"

                # 1. Unauthenticated command blocked, then pair with PIN
                async with connect(uri, ssl=client_ssl) as ws:
                    hello = json.loads(await ws.recv())
                    self.assertEqual(hello["type"], "hello")
                    self.assertTrue(hello["tls"])

                    await ws.send(json.dumps({"type": "mouse", "action": "click"}))
                    blocked = json.loads(await ws.recv())
                    self.assertFalse(blocked["ok"])
                    self.assertEqual(blocked["error"]["code"], "AUTH_REQUIRED")

                    await ws.send(
                        json.dumps(
                            {
                                "id": "p1",
                                "type": "pair",
                                "payload": {"pin": pin, "device_name": "Android Phone"},
                            }
                        )
                    )
                    pair_res = json.loads(await ws.recv())
                    self.assertTrue(pair_res["ok"])
                    device_id = pair_res["data"]["device_id"]
                    device_token = pair_res["data"]["device_token"]

                    await ws.send(json.dumps({"id": "t1", "type": "telemetry", "action": "get"}))
                    telem = json.loads(await ws.recv())
                    self.assertTrue(telem["ok"])
                    self.assertIn("cpu_percent", telem["data"])
                    self.assertIn("memory_percent", telem["data"])

                # Disconnecting authenticated client must fire emergency release
                await asyncio.sleep(0.05)
                self.assertIn("client_disconnected", release_reasons)

                # 2. Reconnect using persistent device_token
                async with connect(uri, ssl=client_ssl) as ws2:
                    await ws2.recv()  # hello
                    await ws2.send(
                        json.dumps(
                            {
                                "id": "a1",
                                "type": "auth",
                                "payload": {
                                    "device_id": device_id,
                                    "device_token": device_token,
                                },
                            }
                        )
                    )
                    auth_res = json.loads(await ws2.recv())
                    self.assertTrue(auth_res["ok"])
                    self.assertEqual(auth_res["data"]["device_id"], device_id)

                    await ws2.send(json.dumps({"id": "ping1", "type": "ping", "payload": {"ts": 123}}))
                    pong = json.loads(await ws2.recv())
                    self.assertEqual(pong["type"], "pong")
                    self.assertEqual(pong["ts"], 123)
            finally:
                await server.stop()


if __name__ == "__main__":
    unittest.main(verbosity=2)

"""Phase 1 verification tests for Windows server configuration and environment checks."""

from __future__ import annotations

import os
import tempfile
import unittest
from pathlib import Path

from config.settings import ServerSettings
from utils.env_check import get_local_ipv4_addresses, run_environment_check


class Phase1EnvironmentTests(unittest.TestCase):
    """Validate Phase 1 settings loader and diagnostic checks."""

    def test_settings_load_defaults_and_creates_runtime_dirs(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            settings = ServerSettings.load(base)
            settings.ensure_runtime_dirs()

            self.assertEqual(settings.host, "0.0.0.0")
            self.assertEqual(settings.ws_port, 8765)
            self.assertEqual(settings.discovery_port, 47821)
            self.assertTrue(settings.use_tls)
            self.assertTrue(settings.data_dir.is_dir())
            self.assertTrue(settings.certs_dir.is_dir())

    def test_settings_respects_dotenv_file(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            (base / ".env").write_text(
                "PCRC_WS_PORT=9123\nPCRC_USE_TLS=false\n",
                encoding="utf-8",
            )
            prev_port = os.environ.pop("PCRC_WS_PORT", None)
            prev_tls = os.environ.pop("PCRC_USE_TLS", None)
            try:
                settings = ServerSettings.load(base)
                self.assertEqual(settings.ws_port, 9123)
                self.assertFalse(settings.use_tls)
            finally:
                os.environ.pop("PCRC_WS_PORT", None)
                os.environ.pop("PCRC_USE_TLS", None)
                if prev_port is not None:
                    os.environ["PCRC_WS_PORT"] = prev_port
                if prev_tls is not None:
                    os.environ["PCRC_USE_TLS"] = prev_tls

    def test_local_ipv4_helper_returns_list(self) -> None:
        ips = get_local_ipv4_addresses()
        self.assertIsInstance(ips, list)
        for ip in ips:
            self.assertFalse(ip.startswith("127."))

    def test_run_environment_check_succeeds(self) -> None:
        exit_code = run_environment_check()
        self.assertEqual(exit_code, 0)


if __name__ == "__main__":
    unittest.main()

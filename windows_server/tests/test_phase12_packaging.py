"""Phase 12 tests for frozen-executable persistent data path resolution."""

from __future__ import annotations

import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

_SERVER_ROOT = Path(__file__).resolve().parent.parent
if str(_SERVER_ROOT) not in sys.path:
    sys.path.insert(0, str(_SERVER_ROOT))

from config.settings import ServerSettings  # noqa: E402


class TestPackagingSettings(unittest.TestCase):
    def test_frozen_exe_uses_localappdata_for_persistent_state(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            fake_exe = Path(tmp) / "dist" / "PCRemoteServer.exe"
            fake_local = Path(tmp) / "LocalAppData"
            with (
                patch.object(sys, "frozen", True, create=True),
                patch.object(sys, "executable", str(fake_exe)),
                patch.dict(os.environ, {"LOCALAPPDATA": str(fake_local)}, clear=False),
            ):
                settings = ServerSettings.load()
                self.assertEqual(settings.base_dir, fake_exe.parent.resolve())
                self.assertEqual(settings.data_dir, fake_local / "PCRemoteController")
                self.assertEqual(
                    settings.trusted_devices_file,
                    fake_local / "PCRemoteController" / "trusted_devices.json",
                )

    def test_dev_mode_uses_server_data_dir(self) -> None:
        settings = ServerSettings.load()
        self.assertEqual(settings.data_dir, _SERVER_ROOT.resolve() / "data")


if __name__ == "__main__":
    unittest.main(verbosity=2)

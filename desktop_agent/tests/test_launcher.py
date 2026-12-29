import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from handlers.launcher import Launcher
from protocol.messages import parse


class LauncherTests(unittest.TestCase):
    def test_envelope(self):
        for data in [
            {"id": "bad"},
            {"id": "a" * 16, "args": "extra"},
            {"path": "calc.exe"},
            {"id": None},
        ]:
            with self.assertRaises(ValueError):
                parse(
                    json.dumps(
                        {
                            "v": 1,
                            "type": "command",
                            "action": "apps.open",
                            "request_id": "1",
                            "payload": data,
                        }
                    )
                )

    @patch("handlers.launcher.os.startfile")
    def test_local_approval_and_revocation(self, start):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            launcher = Launcher(root)
            self.assertEqual(launcher.handle("apps.list", {}), {"apps": []})
            launcher.add("Calculator")
            restored = Launcher(root)
            (item,) = restored.handle("apps.list", {})["apps"]
            self.assertEqual(set(item), {"id", "name"})
            request = {"id": item["id"]}
            self.assertEqual(restored.handle("apps.open", request), {})
            self.assertIsNone(restored.handle("apps.open", request))
            restored.remove(item["id"])
            self.assertIsNone(Launcher(root).handle("apps.open", request))
            start.assert_called_once()

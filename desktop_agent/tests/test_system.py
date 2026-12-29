import json
import unittest
from unittest.mock import patch

from handlers.system import POWER, System
from protocol.messages import parse
from services.pc_monitor import snapshot


class SystemTests(unittest.IsolatedAsyncioTestCase):
    def test_validation(self):
        for action, payload in [
            ("prepare", {"choice": "other"}),
            ("status", {"extra": 1}),
            ("confirm", {"choice": "shutdown"}),
            ("prepare", {"choice": "lock", "argument": 1}),
            ("restart", {}),
        ]:
            with self.assertRaises(ValueError):
                parse(
                    json.dumps(
                        {
                            "v": 1,
                            "type": "command",
                            "request_id": "1",
                            "action": "system." + action,
                            "payload": payload,
                        }
                    )
                )

    @patch("handlers.system.execute", return_value=True)
    async def test_single_use(self, execute):
        service = System()
        for choice in POWER:
            payload = {"choice": choice}
            payload.update(await service.handle("system.prepare", payload))
            self.assertIsNone(await System().handle("system.confirm", payload))
            self.assertEqual(await service.handle("system.confirm", payload), {})
            self.assertIsNone(await service.handle("system.confirm", payload))
            execute.assert_called_with(choice)
        self.assertEqual(execute.call_count, 4)

    @patch("handlers.system.execute")
    async def test_expired_and_mismatched(self, execute):
        service = System()
        token = await service.handle("system.prepare", {"choice": "lock"})
        self.assertIsNone(
            await service.handle("system.confirm", {"choice": "restart", **token})
        )
        with patch("handlers.system.time.monotonic", return_value=-40):
            token = await service.handle("system.prepare", {"choice": "sleep"})
        self.assertIsNone(
            await service.handle("system.confirm", {"choice": "sleep", **token})
        )
        execute.assert_not_called()

    @patch("services.pc_monitor.psutil.sensors_battery", return_value=None)
    def test_no_battery(self, _):
        result = snapshot()
        self.assertIsNone(result["battery"])
        for key in ("cpu", "ram", "disk"):
            self.assertTrue(0 <= result[key] <= 100)

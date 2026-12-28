import unittest
from unittest.mock import AsyncMock, Mock, patch

from server.network import NetworkProbe


class NetworkTest(unittest.IsolatedAsyncioTestCase):
    async def test_recheck_without_reusing_old_addresses(self):
        probe = NetworkProbe()
        proc = Mock(returncode=None)
        proc.stdin.drain = AsyncMock()
        proc.stdout.readline = AsyncMock(
            side_effect=[
                b"OK 192.168.1.8 192.168.1.8 127.0.0.1 203.0.113.2\r\n",
                b"OK \r\n",
                b"ERROR\r\n",
            ]
        )
        proc.wait = AsyncMock()
        with patch("asyncio.create_subprocess_exec", return_value=proc) as start:
            self.assertEqual(await probe.addresses(), ["192.168.1.8"])
            self.assertEqual(await probe.addresses(), [])
            self.assertEqual(await probe.addresses(), [])
            start.assert_called_once()
            proc.kill.assert_called_once()
            self.assertIsNone(probe.process)

    async def test_timeout_fails_closed(self):
        probe = NetworkProbe()
        probe._query = AsyncMock(side_effect=TimeoutError)
        self.assertEqual(await probe.addresses(), [])

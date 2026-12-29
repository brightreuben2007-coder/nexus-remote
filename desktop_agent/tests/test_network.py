import unittest
from ipaddress import ip_address
from unittest.mock import AsyncMock, Mock, patch

from server.network import NetworkProbe, permitted_pair


class NetworkTest(unittest.IsolatedAsyncioTestCase):
    def test_transport_separation(self):
        lan = ip_address("192.168.1.8")
        tail = ip_address("100.64.0.3")
        self.assertTrue(permitted_pair(tail, ip_address("100.127.255.254")))
        self.assertFalse(permitted_pair(lan, tail))
        self.assertFalse(permitted_pair(tail, lan))
        self.assertFalse(permitted_pair(tail, ip_address("100.100.100.100")))
        self.assertFalse(permitted_pair(tail, ip_address("100.128.0.1")))

    async def test_only_confirmed_tailscale_adapter(self):
        probe = NetworkProbe()
        proc = Mock(returncode=None)
        proc.stdin.drain = AsyncMock()
        proc.stdout.readline = AsyncMock(
            side_effect=[
                b"OK 100.65.2.7 192.168.1.2 TS=100.64.0.9\n",
                b"OK  TS=100.64.0.9\n",
                b"OK  TS=203.0.113.1\n",
            ]
        )
        probe.process = proc
        self.assertEqual(await probe.addresses(), ["192.168.1.2", "100.64.0.9"])
        self.assertEqual(await probe.addresses(), ["100.64.0.9"])
        self.assertEqual(await probe.addresses(), [])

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

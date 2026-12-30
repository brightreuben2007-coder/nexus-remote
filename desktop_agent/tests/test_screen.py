import asyncio
import json
import time
import unittest
from types import SimpleNamespace
from unittest.mock import patch

from aiortc import RTCConfiguration, RTCPeerConnection, RTCSessionDescription
from av import VideoFrame
from handlers.screen import Desktop, Sharing, output_size, restrict_sdp
from protocol.messages import parse


def command(action, payload):
    return json.dumps(
        {
            "type": "command",
            "v": 1,
            "request_id": "1",
            "action": action,
            "payload": payload,
        }
    )


class ScreenTest(unittest.IsolatedAsyncioTestCase):
    def test_capture_detaches_from_reused_pixels(self):
        import numpy as np

        pixels = np.zeros((1080, 1920, 4), dtype=np.uint8)
        track = Desktop()
        self.addCleanup(track.stop)
        track.camera = SimpleNamespace(grab=lambda **kw: pixels, release=lambda: None)
        first = track.capture()
        pixels.fill(255)
        track.settings = (0, 540, 30)
        second = track.capture()
        self.assertEqual((first.width, first.height), (1280, 720))
        self.assertEqual((second.width, second.height), (960, 540))
        self.assertLess(first.to_ndarray()[0, 0], 32)
        self.assertGreater(second.to_ndarray()[0, 0], 220)

    def test_presets_and_validation(self):
        self.assertEqual(output_size(1920, 1080, 540), (960, 540))
        self.assertEqual(output_size(1080, 1920, 720), (720, 1280))
        self.assertEqual(output_size(1280, 720, 1080), (1280, 720))
        settings = {"height": 720, "fps": 24, "monitor": 0}
        self.assertEqual(parse(command("screen.configure", settings))[0], "screen")
        for change in [
            {"fps": 61},
            {"fps": 60, "height": 1080},
            {"height": 4320},
            {"monitor": -1},
            {"monitor": True},
            {"x": 1},
        ]:
            with self.assertRaises(ValueError):
                parse(command("screen.configure", settings | change))

    async def test_settings_require_owner_and_known_display(self):
        share = Sharing()
        share.indicate = lambda _: None
        share.permit("phone", True)
        share.owner = object()
        share.peer = SimpleNamespace(signalingState="stable")
        share.track = Desktop()
        self.addCleanup(share.track.stop)
        share.cpu = SimpleNamespace(cpu_percent=lambda: 0)
        data = {"height": 1080, "fps": 15, "monitor": 1}

        async def configure(owner):
            return (await share.handle(owner, "phone", "screen.configure", data))[
                "state"
            ]

        self.assertEqual(await configure(object()), "stopped")
        self.assertEqual(await configure(share.owner), "unavailable")
        monitors = [{"width": 1920, "height": 1080}, {"width": 1280, "height": 720}]
        with patch("handlers.screen.displays", return_value=monitors):
            result = await share.handle(
                share.owner, "phone", "screen.list_monitors", {}
            )
        self.assertEqual(result["monitors"], [[1920, 1080], [1280, 720]])
        self.assertEqual(await configure(share.owner), "live")
        self.assertEqual(share.track.settings, (1, 1080, 15))
        data.update(height=720, fps=60)
        self.assertEqual(await configure(share.owner), "unavailable")
        share.track.accelerated = True
        self.assertEqual(await configure(share.owner), "live")
        self.assertEqual(share.track.settings, (1, 720, 60))

    def test_message_limits(self):
        sdp = {"sdp": "v=0" + "x" * 9000}
        self.assertEqual(parse(command("screen.answer", sdp))[0], "screen")
        for action, payload in [
            ("screen.answer", {"sdp": "v=0" + "x" * 65536}),
            ("screen.start", sdp),
            ("screen.pointer", {}),
            ("screen.answer", {}),
            ("screen.stop", {"id": 1}),
            ("appearance.accent", sdp),
        ]:
            with self.assertRaises(ValueError):
                parse(command(action, payload))

    def test_candidates(self):
        sdp = "m=video 9 UDP/TLS/RTP/SAVPF 96\r\na=candidate:0 1 UDP 1 192.168.1.1 443 typ host\r\na=candidate:1 1 UDP 1 192.168.1.2 444 typ host\r\n"
        self.assertNotIn("192.168.1.2", restrict_sdp(sdp, "192.168.1.1"))
        with self.assertRaises(ValueError):
            restrict_sdp(sdp + "m=audio 9 RTP 0", "192.168.1.1")

    async def test_consent_owner_and_timeout(self):
        sharing = Sharing()
        events = []
        sharing.indicate = events.append
        ws = SimpleNamespace(
            local_address=("127.0.0.1", 1), remote_address=("127.0.0.1", 2)
        )
        self.assertEqual(
            (await sharing.handle(ws, "A", "screen.start", {}))["state"], "denied"
        )
        self.assertFalse(events)
        with patch("aioice.ice.get_host_addresses", return_value=["127.0.0.1"]):
            for reason in ("revoke", "timeout"):
                sharing.permit("A", True)
                data = await sharing.handle(ws, "A", "screen.start", {})
                self.assertEqual(data["state"], "offer")
                self.assertEqual(events[-1], "A")
                self.assertIn("a=sendonly", data["sdp"])
                self.assertNotIn("m=audio", data["sdp"])
                self.assertIsNone(sharing.track.first)
                await sharing.handle(object(), "A", "screen.stop", {})
                self.assertIs(sharing.owner, ws)
                if reason == "timeout":
                    sharing.deadline = time.monotonic() - 1
                    sharing.check()
                else:
                    sharing.permit("A", False)
                self.assertIsNone(sharing.owner)
                self.assertIsNone(events[-1])
                await asyncio.gather(*sharing.closing)

    async def test_synthetic_stream(self):
        with (
            patch("aioice.ice.get_host_addresses", return_value=["127.0.0.1"]),
            patch.object(
                Desktop, "capture", lambda _: VideoFrame(1280, 720, "yuv420p")
            ),
        ):
            receiver = RTCPeerConnection(RTCConfiguration(iceServers=[]))
            sharing = Sharing()
            sharing.indicate = lambda _: None
            sharing.permit("A", True)
            ws = SimpleNamespace(
                local_address=("127.0.0.1", 1), remote_address=("127.0.0.1", 2)
            )
            try:
                data = await sharing.handle(ws, "A", "screen.start", {})
                await receiver.setRemoteDescription(
                    RTCSessionDescription(data["sdp"], "offer")
                )
                await receiver.setLocalDescription(await receiver.createAnswer())
                result = await sharing.handle(
                    ws, "A", "screen.answer", {"sdp": receiver.localDescription.sdp}
                )
                self.assertEqual(result["state"], "live")
                frame = await asyncio.wait_for(
                    receiver.getReceivers()[0].track.recv(), 6
                )
                self.assertEqual((frame.width, frame.height), (1280, 720))
            finally:
                sharing.stop()
                await asyncio.gather(receiver.close(), *sharing.closing)

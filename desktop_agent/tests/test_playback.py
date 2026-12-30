import asyncio
import threading
import unittest
from types import SimpleNamespace
from unittest.mock import patch

import numpy as np
from aiortc import RTCConfiguration, RTCPeerConnection, RTCSessionDescription
from aiortc.mediastreams import MediaStreamError
from av import VideoFrame
from handlers.playback import Playback
from handlers.screen import Desktop, Sharing
from protocol.messages import parse

from tests.test_screen import command


class PlaybackTests(unittest.IsolatedAsyncioTestCase):
    def test_schema(self):
        for value in (True, False):
            self.assertEqual(
                parse(command("screen.audio", {"enabled": value}))[0], "screen"
            )
        for data in ({}, {"enabled": 1}, {"enabled": True, "input": "mic"}):
            with self.assertRaises(ValueError):
                parse(command("screen.audio", data))

    async def test_device_failure(self):
        def fail(stop, push):
            raise OSError

        audio = Playback(fail)
        audio.enable()
        await asyncio.sleep(0.1)
        self.assertFalse(audio.enabled)
        self.assertTrue(audio.failed)
        audio.stop()
        with self.assertRaises(MediaStreamError):
            await audio.recv()

    async def test_authenticated_audio_with_generated_signal(self):
        stopped = threading.Event()
        started = threading.Event()

        def signal(stop, push):
            started.set()
            wave = (np.sin(np.arange(960) * np.pi / 48) * 14000).astype(np.int16)
            stereo = np.repeat(wave, 2).tobytes()
            while not stop.wait(0.02):
                push(stereo)
            stopped.set()

        with (
            patch("aioice.ice.get_host_addresses", return_value=["127.0.0.1"]),
            patch("handlers.screen.Playback", lambda: Playback(signal)),
            patch("handlers.quick_sync.prepare", return_value=None),
            patch.object(Desktop, "capture", lambda _: VideoFrame(640, 360, "yuv420p")),
        ):
            receiver = RTCPeerConnection(RTCConfiguration(iceServers=[]))
            sharing = Sharing()
            sharing.indicate = lambda _: None
            sharing.permit("A", True)
            ws = SimpleNamespace(
                local_address=("127.0.0.1", 1), remote_address=("127.0.0.1", 2)
            )

            async def toggle(owner, enabled):
                return await sharing.handle(
                    owner, "A", "screen.audio", {"enabled": enabled}
                )

            try:
                offer = await sharing.handle(
                    ws, "A", "screen.start", {}, with_audio=True
                )
                self.assertTrue(offer["audio"])
                self.assertEqual(offer["sdp"].count("a=sendonly"), 2)
                await receiver.setRemoteDescription(
                    RTCSessionDescription(offer["sdp"], "offer")
                )
                await receiver.setLocalDescription(await receiver.createAnswer())
                result = await sharing.handle(
                    ws, "A", "screen.answer", {"sdp": receiver.localDescription.sdp}
                )
                self.assertEqual(result["state"], "live")
                video, audio = [r.track for r in receiver.getReceivers()]
                await asyncio.wait_for(video.recv(), 6)
                self.assertEqual((await toggle(object(), True))["state"], "stopped")
                self.assertFalse(started.is_set())
                self.assertTrue((await toggle(ws, True))["audio"])
                frame = await asyncio.wait_for(audio.recv(), 4)
                self.assertEqual(frame.sample_rate, 48000)
                self.assertGreater(np.abs(frame.to_ndarray()).max(), 100)
                self.assertFalse((await toggle(ws, False))["audio"])
                self.assertTrue(await asyncio.to_thread(stopped.wait, 1))
                await asyncio.wait_for(video.recv(), 2)
                stopped.clear()
                started.clear()
                self.assertTrue((await toggle(ws, True))["audio"])
                self.assertTrue(await asyncio.to_thread(started.wait, 1))
                sharing.permit("A", False)
                self.assertTrue(await asyncio.to_thread(stopped.wait, 1))
                self.assertIsNone(sharing.audio)
            finally:
                sharing.stop()
                await asyncio.gather(receiver.close(), *sharing.closing)

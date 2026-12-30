import unittest
from fractions import Fraction
from types import SimpleNamespace
from unittest.mock import patch

import av
from aiortc.codecs.base import EncoderConfig
from handlers.quick_sync import QuickSync, bind_encoder, prepare


class QuickSyncTests(unittest.TestCase):
    def test_software_on_missing_driver(self):
        with patch("handlers.quick_sync.open_encoder", side_effect=OSError):
            self.assertIsNone(prepare())
            track = SimpleNamespace(
                settings=(0, 720, 60), accelerated=True, prepared=None
            )
            encoder = QuickSync(track)
            frame = av.VideoFrame(640, 360, "nv12")
            frame.pts, frame.time_base = 4321, Fraction(1, 90000)
            payloads, pts = encoder.encode(
                frame, config=EncoderConfig(max_payload_size=1100)
            )
            self.assertTrue(payloads)
            self.assertEqual(pts, 4321)
            self.assertFalse(track.accelerated)
            self.assertEqual(track.settings[2], 30)

    def test_only_negotiated_h264_sender_is_modified(self):
        sender = SimpleNamespace()
        sender._RTCRtpSender__encoder = None
        sender._RTCRtpSender__codec = SimpleNamespace(mimeType="video/VP8")
        track = SimpleNamespace(prepared=None)
        bind_encoder(sender, track)
        self.assertIsNone(sender._RTCRtpSender__encoder)
        sender._RTCRtpSender__codec.mimeType = "video/H264"
        bind_encoder(sender, track)
        self.assertIsInstance(sender._RTCRtpSender__encoder, QuickSync)

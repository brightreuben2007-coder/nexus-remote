"""Per-stream Intel Quick Sync support for the pinned aiortc 1.18 sender."""

from fractions import Fraction

import av
from aiortc import RTCRtpSender
from aiortc.codecs.h264 import H264Encoder


def open_encoder(width, height, rate, bitrate):
    codec = av.CodecContext.create("h264_qsv", "w")
    codec.width = width
    codec.height = height
    codec.pix_fmt = "nv12"
    codec.framerate = Fraction(rate, 1)
    codec.time_base = Fraction(1, rate)
    codec.bit_rate = bitrate
    codec.gop_size = 2 * rate
    codec.max_b_frames = 0
    codec.options = {
        "async_depth": "1",
        "preset": "veryfast",
        "low_delay_brc": "1",
        "profile": "baseline",
        "forced_idr": "1",
    }
    codec.open()
    return codec


def prepare():
    try:
        return open_encoder(1280, 720, 30, 1000000)
    except (OSError, ValueError, RuntimeError, av.FFmpegError):
        return None


class QuickSync(H264Encoder):
    def __init__(self, track):
        super().__init__()
        self.track = track
        self.codec = track.prepared
        self.spec = (1280, 720, 30)
        track.prepared = None
        self.hardware = True
        self.sequence = 0

    def _encode_frame(self, frame, *, force_keyframe, target_bitrate):
        if self.hardware:
            try:
                spec = frame.width, frame.height, self.track.settings[2]
                if (
                    self.codec is None
                    or self.spec != spec
                    or abs(self.codec.bit_rate - target_bitrate)
                    > self.codec.bit_rate * 0.25
                ):
                    self.codec = open_encoder(*spec, target_bitrate)
                    self.spec = spec
                    self.sequence = 0
                # Keep the original capture timestamps for aiortc RTP packetization.
                original_pts, original_base = frame.pts, frame.time_base
                surface = frame.reformat(format="nv12")
                surface.pts = self.sequence
                surface.time_base = self.codec.time_base
                self.sequence += 1
                surface.pict_type = (
                    av.video.frame.PictureType.I
                    if force_keyframe
                    else av.video.frame.PictureType.NONE
                )
                try:
                    data = b"".join(bytes(p) for p in self.codec.encode(surface))
                finally:
                    frame.pts, frame.time_base = original_pts, original_base
                if not data:
                    raise RuntimeError("Delayed encoder")
                self.track.accelerated = True
                yield from self._split_bitstream(data)
                return
            except (OSError, ValueError, RuntimeError, av.FFmpegError):
                self.reset()
                self.hardware = self.track.accelerated = False
                if self.track.settings[2] == 60:
                    self.track.settings = (*self.track.settings[:2], 30)
                force_keyframe = True
        yield from super()._encode_frame(
            frame.reformat(format="yuv420p"),
            force_keyframe=force_keyframe,
            target_bitrate=target_bitrate,
        )


def prefer_hardware(transceiver):
    codecs = RTCRtpSender.getCapabilities("video").codecs
    transceiver.setCodecPreferences(
        sorted(codecs, key=lambda c: c.mimeType.lower() != "video/h264")
    )


def bind_encoder(sender, track):
    # aiortc 1.18 has no public per-sender factory. Bind only after negotiation,
    # inside the first recv, before the sender creates its default encoder.
    codec = getattr(sender, "_RTCRtpSender__codec", None)
    if (
        codec
        and codec.mimeType.lower() == "video/h264"
        and getattr(sender, "_RTCRtpSender__encoder", False) is None
    ):
        sender._RTCRtpSender__encoder = QuickSync(track)

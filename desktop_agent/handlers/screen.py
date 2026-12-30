"""One consented, video-only peer. No frame storage or external ICE services."""

import asyncio
import time
from concurrent.futures import ThreadPoolExecutor
from fractions import Fraction

import psutil
from aiortc import (
    RTCConfiguration,
    RTCPeerConnection,
    RTCSessionDescription,
    VideoStreamTrack,
)
from aiortc.mediastreams import MediaStreamError
from av import VideoFrame


def restrict_sdp(sdp, address):
    lines = []
    for line in sdp.splitlines():
        if line.startswith("a=candidate:"):
            fields = line.split()
            if (
                len(fields) < 8
                or fields[2].lower() != "udp"
                or fields[4] != address
                or fields[6:8] != ["typ", "host"]
            ):
                continue
        if line.startswith("c=IN "):
            line = "c=IN IP4 " + address
        lines.append(line)
    if [line.split()[0] for line in lines if line.startswith("m=")] != ["m=video"]:
        raise ValueError
    return "\r\n".join(lines) + "\r\n"


class Desktop(VideoStreamTrack):
    def __init__(self):
        super().__init__()
        self.pool = ThreadPoolExecutor(max_workers=1, thread_name_prefix="desktop")
        self.camera = None
        self.fallback = None
        self.first = None
        self.last = 0
        self.frames = 0

    def capture(self):
        if self.readyState != "live":
            raise MediaStreamError
        image = None
        if self.fallback is None:
            try:
                if self.camera is None:
                    import dxcam

                    self.camera = dxcam.create(
                        output_color="BGRA", processor_backend="numpy"
                    )
                image = self.camera.grab(new_frame_only=False)
            except (
                ImportError,
                RuntimeError,
                OSError,
                ValueError,
                IndexError,
                AttributeError,
            ):
                image = None
        if image is None:
            import mss
            import numpy as np

            if self.fallback is None:
                self.fallback = mss.MSS()
            monitor = next(
                (m for m in self.fallback.monitors[1:] if m["left"] == m["top"] == 0),
                self.fallback.monitors[1],
            )
            image = np.asarray(self.fallback.grab(monitor))
        frame = VideoFrame.from_ndarray(image, format="bgra")
        ratio = min(1280 / frame.width, 720 / frame.height)
        return frame.reformat(
            width=max(2, int(frame.width * ratio) // 2 * 2),
            height=max(2, int(frame.height * ratio) // 2 * 2),
            format="yuv420p",
        )

    async def recv(self):
        await asyncio.sleep(max(0, self.last + 1 / 30 - time.monotonic()))
        if self.readyState != "live":
            raise MediaStreamError
        self.last = time.monotonic()
        try:
            frame = await asyncio.get_running_loop().run_in_executor(
                self.pool, self.capture
            )
        except Exception:  # noqa: BLE001 - never log native capture errors or frame data
            self.stop()
            raise MediaStreamError from None
        if self.readyState != "live":
            raise MediaStreamError
        if self.first is None:
            self.first = self.last
        self.frames += 1
        frame.pts = int((self.last - self.first) * 90000)
        frame.time_base = Fraction(1, 90000)
        return frame

    def release(self):
        if self.camera is not None:
            self.camera.release()
        if self.fallback is not None:
            self.fallback.close()

    def stop(self):
        if self.readyState == "live":
            super().stop()
            self.pool.submit(self.release)
            self.pool.shutdown(wait=False)


class Sharing:
    def __init__(self):
        self.allowed = set()
        self.owner = None
        self.label = None
        self.peer = None
        self.track = None
        self.deadline = 0
        self.indicate = None
        self.closing = set()

    def permit(self, label, allowed):
        if allowed:
            self.allowed.add(label)
        else:
            self.allowed.discard(label)
            if label == self.label:
                self.stop()

    def stop(self):
        if self.peer is None:
            return
        peer = self.peer
        self.owner = self.label = self.peer = None
        self.track.stop()
        self.track = None
        task = asyncio.create_task(peer.close())
        self.closing.add(task)
        task.add_done_callback(self.closing.discard)
        if self.indicate:
            self.indicate(None)

    def check(self):
        if self.peer and (
            time.monotonic() > self.deadline
            or self.track.readyState != "live"
            or self.peer.connectionState in ("closed", "failed")
        ):
            self.stop()

    async def handle(self, ws, label, action, data):
        if label not in self.allowed or not self.indicate:
            return {"state": "denied"}
        if action == "screen.start":
            if self.owner is not None:
                return {"state": "busy"}
            self.owner, self.label = ws, label
            self.deadline = time.monotonic() + 15
            self.peer = peer = RTCPeerConnection(RTCConfiguration(iceServers=[]))
            self.track = Desktop()
            self.cpu = psutil.Process()
            self.cpu.cpu_percent()
            try:
                self.indicate(label)
                peer.addTrack(self.track)
                peer.getTransceivers()[0].direction = "sendonly"
                await asyncio.wait_for(
                    peer.setLocalDescription(await peer.createOffer()), 4
                )
                if self.peer is not peer:
                    return {"state": "stopped"}
                sdp = restrict_sdp(peer.localDescription.sdp, ws.local_address[0])
                if "a=candidate:" not in sdp:
                    raise ValueError
                return {"state": "offer", "sdp": sdp}
            except Exception:  # noqa: BLE001 - stop on any native or SDP failure without logging SDP
                if self.peer is peer:
                    self.stop()
                return {"state": "failed"}
        if ws is not self.owner:
            return {"state": "stopped"}
        if action == "screen.stop":
            self.stop()
            return {"state": "stopped"}
        if action == "screen.answer":
            peer = self.peer
            try:
                if (
                    peer.signalingState != "have-local-offer"
                    or time.monotonic() > self.deadline
                ):
                    raise ValueError
                sdp = restrict_sdp(data["sdp"], ws.remote_address[0])
                if "a=recvonly" not in sdp.splitlines():
                    raise ValueError
                await asyncio.wait_for(
                    peer.setRemoteDescription(
                        RTCSessionDescription(sdp=sdp, type="answer")
                    ),
                    3,
                )
                if self.peer is not peer:
                    return {"state": "stopped"}
                self.deadline = time.monotonic() + 5
            except Exception:  # noqa: BLE001 - same fail-closed boundary for remote descriptions
                if self.peer is peer:
                    self.stop()
                return {"state": "failed"}
        if self.peer.signalingState != "stable":
            return {"state": "waiting"}
        self.deadline = time.monotonic() + 5
        first = self.track.first
        return {
            "state": "live",
            "cpu": round(self.cpu.cpu_percent() / max(1, psutil.cpu_count() or 1), 1),
            "age": round((time.monotonic() - first) * 1000) if first else None,
        }

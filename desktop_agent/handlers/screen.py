"""One consented video peer with optional pointer input over authenticated WSS."""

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
from av.video.reformatter import Interpolation, VideoReformatter
from handlers import quick_sync
from handlers.playback import Playback


def restrict_sdp(sdp, address, audio=False):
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
    expected = ["m=video", "m=audio"] if audio else ["m=video"]
    if [line.split()[0] for line in lines if line.startswith("m=")] != expected:
        raise ValueError
    return "\r\n".join(lines) + "\r\n"


def displays():
    import mss

    with mss.MSS() as source:
        # Index zero in MSS is the combined desktop. Never expose that as a monitor.
        return sorted(
            source.monitors[1:],
            key=lambda m: (m["left"] != 0 or m["top"] != 0, m["left"], m["top"]),
        )[:16]


def output_size(width, height, preset):
    long_side = preset * 16 // 9
    ratio = min(long_side / max(width, height), preset / min(width, height), 1)
    return tuple(max(2, int(side * ratio) // 2 * 2) for side in (width, height))


class Desktop(VideoStreamTrack):
    def __init__(self):
        super().__init__()
        self.pool = ThreadPoolExecutor(max_workers=1, thread_name_prefix="desktop")
        self.scaler = VideoReformatter()
        self.camera = None
        self.fallback = None
        self.first = None
        self.last = self.next_due = 0
        self.frames = 0
        self.monitors = []
        self.settings = (0, 720, 30)
        self.sender = self.prepared = None
        self.accelerated = False

    def capture(self):
        if self.readyState != "live":
            raise MediaStreamError
        image = None
        index, preset, _ = self.settings
        if index == 0 and self.fallback is None:
            try:
                if self.camera is None:
                    import dxcam

                    self.camera = dxcam.create(
                        output_color="BGRA", processor_backend="numpy"
                    )
                image = self.camera.grab(copy=False, new_frame_only=False)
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
            monitor = (
                self.monitors[index]
                if self.monitors
                else next(
                    (
                        m
                        for m in self.fallback.monitors[1:]
                        if m["left"] == m["top"] == 0
                    ),
                    self.fallback.monitors[1],
                )
            )
            image = np.asarray(self.fallback.grab(monitor))
        # Borrow pixels only on this single worker. Reformat produces an
        # independent YUV frame before the next grab can reuse the buffer.
        frame = VideoFrame.from_numpy_buffer(image, format="bgra")
        width, height = output_size(frame.width, frame.height, preset)
        return self.scaler.reformat(
            frame,
            interpolation=Interpolation.FAST_BILINEAR,
            width=width,
            height=height,
            format="nv12" if self.accelerated else "yuv420p",
        )

    async def recv(self):
        # Python on Windows uses a high-resolution wait on this worker.
        # Avoid rounding short 60 Hz waits up to a full asyncio timer tick.
        due = self.next_due
        if due > time.perf_counter():
            await asyncio.get_running_loop().run_in_executor(
                self.pool, time.sleep, max(0, due - time.perf_counter())
            )
        if self.readyState != "live":
            raise MediaStreamError
        if self.sender is not None:
            quick_sync.bind_encoder(self.sender, self)
            self.sender = None
        self.last = time.perf_counter()
        period = 1 / self.settings[2]
        self.next_due = max(due + period, self.last + period * 0.9)
        capture_started = time.monotonic()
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
            self.first = capture_started
            self.origin = self.last
        self.frames += 1
        frame.pts = int((self.last - self.origin) * 90000)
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
    def __init__(self, mouse=None):
        self.mouse = mouse
        self.control = False
        self.allowed = set()
        self.owner = None
        self.label = None
        self.peer = None
        self.track = self.audio = None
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
        self.stop_control()
        peer = self.peer
        self.owner = self.label = self.peer = None
        if self.audio is not None:
            self.audio.stop()
            self.audio = None
        self.track.stop()
        self.track = None
        task = asyncio.create_task(peer.close())
        self.closing.add(task)
        task.add_done_callback(self.closing.discard)
        if self.indicate:
            self.indicate(None)

    def stop_control(self):
        self.control = False
        if self.mouse and self.track is not None:
            self.mouse.release(self.track)

    async def pointer(self, data):
        track = self.track
        op = data["op"]
        if op == "disable":
            self.stop_control()
            return {"state": "view"}
        if (
            not self.mouse
            or self.peer.connectionState != "connected"
            or time.monotonic() > self.deadline
            or track.readyState != "live"
            or not track.frames
        ):
            self.stop_control()
            return {"state": "blocked"}
        if op == "enable":
            self.stop_control()
            try:
                current = await asyncio.wait_for(asyncio.to_thread(displays), 2)
            except (RuntimeError, OSError, ValueError, ImportError):
                return {"state": "blocked"}
            if (
                track is not self.track
                or not current
                or (track.monitors and current != track.monitors)
            ):
                return {"state": "blocked"}
            track.monitors = current
            self.control = True
            return {"state": "control"}
        if not self.control:
            return {"state": "view"}
        index = track.settings[0]
        if op == "cancel":
            self.mouse.release(track)
        elif data.get("monitor", index) != index:
            self.stop_control()
            return {"state": "blocked"}
        else:
            try:
                if not self.mouse.screen(track, track.monitors[index], data):
                    return {"state": "ignored"}
            except OSError:
                self.stop_control()
                return {"state": "blocked"}
        return {"state": "control"}

    def check(self):
        if self.peer and (
            time.monotonic() > self.deadline
            or self.track.readyState != "live"
            or self.peer.connectionState in ("closed", "failed")
        ):
            self.stop()

    async def handle(self, ws, label, action, data, *, with_audio=False):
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
                sender = peer.addTrack(self.track)
                transceiver = peer.getTransceivers()[0]
                transceiver.direction = "sendonly"
                if with_audio:
                    self.audio = Playback()
                    peer.addTrack(self.audio)
                    peer.getTransceivers()[1].direction = "sendonly"
                try:
                    prepared = await asyncio.wait_for(
                        asyncio.to_thread(quick_sync.prepare), 5
                    )
                except TimeoutError:
                    prepared = None
                if self.peer is not peer:
                    return {"state": "stopped"}
                if prepared is not None:
                    self.track.prepared = prepared
                    quick_sync.prefer_hardware(transceiver)
                    self.track.sender = sender
                await asyncio.wait_for(
                    peer.setLocalDescription(await peer.createOffer()), 4
                )
                if self.peer is not peer:
                    return {"state": "stopped"}
                sdp = restrict_sdp(
                    peer.localDescription.sdp, ws.local_address[0], with_audio
                )
                if "a=candidate:" not in sdp:
                    raise ValueError
                return {
                    "state": "offer",
                    "sdp": sdp,
                    "controls": True,
                    "pointer": self.mouse is not None,
                    "audio": with_audio,
                }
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
                sdp = restrict_sdp(
                    data["sdp"], ws.remote_address[0], self.audio is not None
                )
                sections = sdp.split("\r\nm=")[1:]
                if any(
                    "a=recvonly" not in section.splitlines()
                    or {"a=sendrecv", "a=sendonly", "a=inactive"}.intersection(
                        section.splitlines()
                    )
                    for section in sections
                ):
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
        if action == "screen.audio":
            if self.audio is None:
                return {"state": "unavailable"}
            if data["enabled"]:
                if self.peer.connectionState != "connected":
                    return {"state": "unavailable"}
                self.audio.enable()
            else:
                self.audio.disable()
            return {"state": "live", "audio": self.audio.enabled}
        if action == "screen.pointer":
            return await self.pointer(data)
        if action == "screen.list_monitors":
            track = self.track
            if not track.monitors:
                try:
                    monitors = await asyncio.wait_for(asyncio.to_thread(displays), 2)
                except (RuntimeError, OSError, ValueError, ImportError):
                    return {"state": "unavailable"}
                if track is not self.track:
                    return {"state": "stopped"}
                track.monitors = monitors
            return {
                "state": "live",
                "accelerated": track.accelerated,
                "monitors": [[m["width"], m["height"]] for m in track.monitors],
            }
        if action == "screen.configure":
            self.stop_control()
            index = data["monitor"]
            if index and index >= len(self.track.monitors):
                return {"state": "unavailable"}
            if data["fps"] == 60 and not self.track.accelerated:
                return {"state": "unavailable"}
            self.track.settings = (index, data["height"], data["fps"])
        self.deadline = time.monotonic() + 5
        first = self.track.first
        return {
            "state": "live",
            "audio": self.audio is not None and self.audio.enabled,
            "audio_failed": self.audio is not None and self.audio.failed,
            "accelerated": self.track.accelerated,
            "cpu": round(self.cpu.cpu_percent() / max(1, psutil.cpu_count() or 1), 1),
            "age": round((time.monotonic() - first) * 1000) if first else None,
        }

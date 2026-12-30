"""Opt-in default Windows playback mix. No microphone or file output."""

import asyncio
import ctypes as ct
import threading
import time
from fractions import Fraction

from aiortc import MediaStreamTrack
from aiortc.mediastreams import MediaStreamError
from av import AudioFrame

RATE = 48000
SAMPLES = 960
BLOCK = SAMPLES * 4


def loopback(stop, push):
    import comtypes
    from comtypes import COMMETHOD, GUID, IUnknown
    from pycaw.api.audioclient import WAVEFORMATEX, IAudioClient
    from pycaw.utils import AudioUtilities

    class Capture(IUnknown):
        _iid_ = GUID("{C8ADBD64-E71E-48a0-A4DE-185C395CD317}")
        _methods_ = (
            COMMETHOD(
                [],
                ct.HRESULT,
                "GetBuffer",
                (["out"], ct.POINTER(ct.c_void_p), "data"),
                (["out"], ct.POINTER(ct.c_uint32), "frames"),
                (["out"], ct.POINTER(ct.c_uint32), "flags"),
                (["out"], ct.POINTER(ct.c_uint64), "position"),
                (["out"], ct.POINTER(ct.c_uint64), "timestamp"),
            ),
            COMMETHOD([], ct.HRESULT, "ReleaseBuffer", (["in"], ct.c_uint32, "frames")),
            COMMETHOD(
                [],
                ct.HRESULT,
                "GetNextPacketSize",
                (["out"], ct.POINTER(ct.c_uint32), "frames"),
            ),
        )

    def run():
        speakers = AudioUtilities.GetSpeakers()
        interface = speakers._dev.Activate(
            IAudioClient._iid_, comtypes.CLSCTX_ALL, None
        )
        client = interface.QueryInterface(IAudioClient)
        fmt = WAVEFORMATEX(1, 2, RATE, RATE * 4, 4, 16, 0)
        # Shared WASAPI loopback + automatic PCM conversion to stereo 48 kHz.
        client.Initialize(0, 0x00020000 | 0x80000000, 800000, 0, ct.byref(fmt), None)
        reader = client.GetService(Capture._iid_).QueryInterface(Capture)
        if stop.is_set():
            return
        client.Start()
        try:
            pending = bytearray()
            while not stop.wait(0.004):
                while not stop.is_set() and reader.GetNextPacketSize():
                    data, frames, flags, _, _ = reader.GetBuffer()
                    try:
                        if flags & 1:
                            pending.clear()
                        length = frames * 4
                        if flags & 2:
                            pending.extend(bytes(length))
                        elif data:
                            pending.extend(ct.string_at(data, length))
                    finally:
                        reader.ReleaseBuffer(frames)
                    while len(pending) >= BLOCK:
                        push(bytes(pending[:BLOCK]))
                        del pending[:BLOCK]
        finally:
            client.Stop()

    comtypes.CoInitialize()
    try:
        run()
    finally:
        comtypes.CoUninitialize()


class Playback(MediaStreamTrack):
    kind = "audio"

    def __init__(self, source=loopback):
        super().__init__()
        self.contentHint = "music"
        self.source = source
        self.worker_stop = None
        self.wake = asyncio.Event()
        self.pending = asyncio.Queue(maxsize=2)
        self.origin = time.perf_counter()
        self.next_pts = 0
        self.failed = False

    @property
    def enabled(self):
        return self.worker_stop is not None

    def disable(self):
        if self.worker_stop is not None:
            self.worker_stop.set()
            self.worker_stop = None
        self.wake.clear()
        while not self.pending.empty():
            self.pending.get_nowait()
        self.pending.put_nowait(None)

    def enable(self):
        if self.enabled or self.readyState != "live":
            return
        loop = asyncio.get_running_loop()
        stop = self.worker_stop = threading.Event()
        self.failed = False
        self.wake.set()

        slots = threading.BoundedSemaphore(2)

        def push(block):
            if not stop.is_set() and slots.acquire(blocking=False):
                loop.call_soon_threadsafe(deliver, block)

        def deliver(block):
            if block is not None:
                slots.release()
            if self.worker_stop is not stop:
                return
            if block is None:
                self.failed = True
                self.disable()
                return
            if self.pending.full():
                self.pending.get_nowait()
            self.pending.put_nowait(block)

        def worker():
            try:
                self.source(stop, push)
            except Exception:  # noqa: BLE001 - return a generic failure without logging device data
                return
            finally:
                if not stop.is_set() and not loop.is_closed():
                    loop.call_soon_threadsafe(deliver, None)

        threading.Thread(target=worker, daemon=True, name="playback").start()

    async def recv(self):
        while self.readyState == "live":
            await self.wake.wait()
            if self.readyState != "live":
                break
            block = await self.pending.get()
            if block is None or not self.enabled:
                continue
            frame = AudioFrame(format="s16", layout="stereo", samples=SAMPLES)
            frame.planes[0].update(block)
            frame.sample_rate = RATE
            frame.time_base = Fraction(1, RATE)
            now = int((time.perf_counter() - self.origin) * RATE)
            frame.pts = now if now > self.next_pts + 2 * SAMPLES else self.next_pts
            self.next_pts = frame.pts + SAMPLES
            return frame
        raise MediaStreamError

    def stop(self):
        self.disable()
        super().stop()
        self.wake.set()

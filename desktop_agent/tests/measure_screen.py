"""Loopback-only timing with a mock pad and generated moving test pattern."""

import asyncio
import json
import ssl
import statistics
import tempfile
import time
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import Mock, patch

import numpy as np
import psutil
from aiortc import RTCConfiguration, RTCPeerConnection, RTCSessionDescription
from handlers.playback import Playback
from handlers.screen import Desktop
from protocol.messages import encode
from server.authentication import Registry, identity
from server.websocket_server import Agent
from websockets.asyncio.client import connect

from tests.test_gamepad import frame

capture = Desktop.capture


def pattern(track):
    if track.camera is None:
        pixels = np.zeros((1080, 1920, 4), dtype=np.uint8)
        pixels[:, ::35, 1] = 180
        track.camera = SimpleNamespace(
            grab=lambda **kwargs: pixels, release=lambda: None
        )
    pixels = track.camera.grab()
    old = ((track.frames - 1) * 23) % 1700
    pixels[:, old : old + 180, 2] = 0
    x = (track.frames * 23) % 1700
    pixels[:, x : x + 180, 2] = 240
    return capture(track)


async def sample(ws):
    timings = []
    for i in range(150):
        t = time.perf_counter()
        await ws.send(frame(sample.seq))
        sample.seq += 1
        await ws.send(encode("ping"))
        if json.loads(await ws.recv())["type"] != "pong":
            raise RuntimeError
        timings.append((time.perf_counter() - t) * 1000)
        await asyncio.sleep(0.017)
    print(
        f"Pad + pong mean {statistics.mean(timings):.2f} ms, p95 {sorted(timings)[142]:.2f} ms"
    )


sample.seq = 0


def generated_audio(stop, push):
    wave = (np.sin(np.arange(960) * np.pi / 48) * 12000).astype(np.int16)
    block = np.repeat(wave, 2).tobytes()
    while not stop.wait(0.02):
        push(block)


async def run(rate=30, audio=False):
    with (
        tempfile.TemporaryDirectory() as tmp,
        patch("aioice.ice.get_host_addresses", return_value=["127.0.0.1"]),
        patch.object(Desktop, "capture", pattern),
        patch("handlers.screen.Playback", lambda: Playback(generated_audio)),
    ):
        folder = Path(tmp)
        tls, _ = identity(folder)
        registry = Registry(folder)
        agent = Agent(registry, Mock())
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        ctx.check_hostname = False
        ctx.load_verify_locations(str(folder / "identity.pem"))
        receiver = RTCPeerConnection(RTCConfiguration(iceServers=[]))
        try:
            async with (
                agent.listen("127.0.0.1", 0, tls) as server,
                connect(
                    f"wss://127.0.0.1:{server.sockets[0].getsockname()[1]}",
                    ssl=ctx,
                    proxy=None,
                    additional_headers={"X-Nexus-Audio": "1"} if audio else {},
                ) as ws,
            ):
                await ws.send(encode("pair", code=registry.code))
                label = json.loads(await ws.recv())["payload"]["device"]
                print("OFF")
                await sample(ws)
                share = agent.sharing
                share.indicate = lambda _: None
                share.permit(label, True)

                async def request(i, action, payload):
                    await ws.send(
                        json.dumps(
                            {
                                "v": 1,
                                "type": "command",
                                "request_id": str(i),
                                "action": action,
                                "payload": payload,
                            }
                        )
                    )
                    return json.loads(await ws.recv())["payload"]

                offer = await request(1, "screen.start", {})
                await receiver.setRemoteDescription(
                    RTCSessionDescription(offer["sdp"], "offer")
                )
                await receiver.setLocalDescription(await receiver.createAnswer())
                await request(
                    2, "screen.answer", {"sdp": receiver.localDescription.sdp}
                )
                track = receiver.getReceivers()[0].track
                await asyncio.wait_for(track.recv(), 8)
                print(
                    f"First decode {(time.monotonic() - share.track.first) * 1000:.0f} ms"
                )

                print("Quick Sync:", share.track.accelerated)
                if rate == 60:
                    result = await request(
                        3,
                        "screen.configure",
                        {
                            "monitor": 0,
                            "height": 720,
                            "fps": 60,
                        },
                    )
                    if result["state"] != "live":
                        raise RuntimeError("60 fps unavailable")

                async def count():
                    while True:
                        await track.recv()
                        count.frames += 1

                count.frames = 0
                consumer = asyncio.create_task(count())
                cpu = psutil.Process()
                cpu.cpu_percent()

                async def sent():
                    return sum(
                        s.bytesSent
                        for s in (await share.peer.getStats()).values()
                        if s.type == "outbound-rtp"
                    )

                # Exclude mode renegotiation and initial keyframe from steady rates.
                await asyncio.sleep(1.5)
                count.frames = 0
                cpu.cpu_percent()
                initial = await sent()
                start = time.monotonic()
                print("ON")
                await sample(ws)
                duration = time.monotonic() - start
                print(
                    f"{count.frames / duration:.1f} fps, {(await sent() - initial) * 8 / duration / 1e6:.2f} Mbps, {cpu.cpu_percent() / psutil.cpu_count():.1f}% CPU including receiver"
                )
                consumer.cancel()
                await asyncio.gather(consumer, return_exceptions=True)
                if audio:
                    reply = await request(4, "screen.audio", {"enabled": True})
                    if not reply.get("audio"):
                        raise RuntimeError("Audio unavailable")
                    sound = receiver.getReceivers()[1].track
                    await asyncio.wait_for(sound.recv(), 3)
                    print("VIDEO + GENERATED AUDIO")
                    await sample(ws)
                    await request(5, "screen.audio", {"enabled": False})
                await request(6, "screen.stop", {})
        finally:
            agent.sharing.stop()
            await asyncio.gather(receiver.close(), *agent.sharing.closing)
            agent.controller.close()


if __name__ == "__main__":
    import sys

    asyncio.run(
        asyncio.wait_for(
            run(60 if "--60" in sys.argv else 30, "--audio" in sys.argv), 50
        )
    )

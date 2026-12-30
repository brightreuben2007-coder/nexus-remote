"""Loopback-only timing with a mock pad and generated moving test pattern."""

import asyncio
import json
import ssl
import statistics
import tempfile
import time
from pathlib import Path
from unittest.mock import Mock, patch

import numpy as np
import psutil
from aiortc import RTCConfiguration, RTCPeerConnection, RTCSessionDescription
from av import VideoFrame
from handlers.screen import Desktop
from protocol.messages import encode
from server.authentication import Registry, identity
from server.websocket_server import Agent
from websockets.asyncio.client import connect

from tests.test_gamepad import frame


def pattern(track):
    pixels = np.zeros((1080, 1920, 4), dtype=np.uint8)
    pixels[:, ::35, 1] = 180
    x = (track.frames * 23) % 1700
    pixels[:, x : x + 180, 2] = 240
    return VideoFrame.from_ndarray(pixels, format="bgra").reformat(
        width=1280, height=720, format="yuv420p"
    )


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


async def run():
    with (
        tempfile.TemporaryDirectory() as tmp,
        patch("aioice.ice.get_host_addresses", return_value=["127.0.0.1"]),
        patch.object(Desktop, "capture", pattern),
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
                await request(3, "screen.stop", {})
        finally:
            agent.sharing.stop()
            await asyncio.gather(receiver.close(), *agent.sharing.closing)
            agent.controller.close()


if __name__ == "__main__":
    asyncio.run(run())

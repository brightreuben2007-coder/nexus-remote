"""Optional Windows hardware check. Close games before running this module."""

import asyncio
import ctypes
import json
import os
import shutil
import struct
import tempfile
from pathlib import Path

from gamepad.viiper_backend import ViiperBackend, configured_backend
from server.authentication import Registry, identity
from server.websocket_server import Agent


def states():
    result = {}
    read = ctypes.WinDLL("xinput1_4").XInputGetState
    for slot in range(4):
        buf = ctypes.create_string_buffer(16)
        if read(slot, buf) == 0:
            result[slot] = struct.unpack("<IHBBhhhh", buf.raw)[1:]
    return result


async def run():
    before = states()
    with tempfile.TemporaryDirectory() as folder:
        tls, pin = identity(Path(folder))
        registry = Registry(Path(folder))
        backend = configured_backend(Path(os.environ["LOCALAPPDATA"]) / "NexusRemote")
        agent = Agent(registry, backend)
        try:
            if isinstance(backend, ViiperBackend):
                await asyncio.to_thread(backend.connect)
                for _ in range(100):
                    if states().keys() - before.keys():
                        break
                    await asyncio.sleep(0.1)
                else:
                    raise RuntimeError("VIIPER did not attach an XInput controller")
            async with agent.listen("127.0.0.1", 0, tls) as server:
                port = server.sockets[0].getsockname()[1]
                dart = (
                    Path(shutil.which("flutter")).parent / "cache/dart-sdk/bin/dart.exe"
                )
                proc = await asyncio.create_subprocess_exec(
                    dart,
                    "tool/check_link.dart",
                    cwd="../mobile",
                    stdin=asyncio.subprocess.PIPE,
                    stdout=asyncio.subprocess.PIPE,
                )
                config = {
                    "pin": pin,
                    "port": port,
                    "code": registry.code,
                    "gamepad": True,
                }
                proc.stdin.write((json.dumps(config) + "\n").encode())
                await proc.stdin.drain()
                proc.stdin.close()

                async def checkpoint(name):
                    line = await asyncio.wait_for(proc.stdout.readline(), 30)
                    if line.strip() != name:
                        raise RuntimeError("Missing Dart checkpoint")

                await checkpoint(b"attached")
                (slot,) = states().keys() - before.keys()
                await checkpoint(b"held")
                for _ in range(30):
                    if states()[slot][0] == 4096:
                        break
                    await asyncio.sleep(0.005)
                sample = states()[slot]
                print("Buttons, LT, RT, LX, LY, RX, RY:", sample)
                if sample != (4096, 0, 128, 32767, 0, 0, -32767):
                    raise RuntimeError("Unexpected mapping")
                await asyncio.sleep(0.32)
                if any(states()[slot]):
                    raise RuntimeError("Timeout failed")
                if await asyncio.wait_for(proc.wait(), 10):
                    raise RuntimeError("Dart exited with an error")
                await asyncio.sleep(0.1)
                if any(states()[slot]):
                    raise RuntimeError("Disconnect failed")
                print("PASS: Dart to Windows XInput, timeout and release")
        finally:
            agent.controller.close()


if __name__ == "__main__":
    asyncio.run(run())

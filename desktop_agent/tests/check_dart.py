"""Run from desktop_agent with the Flutter SDK available on PATH."""

import asyncio
import json
import shutil
import tempfile
from pathlib import Path

from server.authentication import Registry, identity
from server.websocket_server import Agent


async def check():
    with tempfile.TemporaryDirectory() as folder:
        tls, pin = identity(Path(folder))
        registry = Registry(Path(folder))
        async with Agent(registry).listen("127.0.0.1", 0, tls) as server:
            port = server.sockets[0].getsockname()[1]
            dart = Path(shutil.which("flutter")).parent / "cache/dart-sdk/bin/dart.exe"
            proc = await asyncio.create_subprocess_exec(
                dart,
                "tool/check_link.dart",
                cwd="../mobile",
                stdin=asyncio.subprocess.PIPE,
            )
            data = json.dumps(
                {"pin": pin, "port": port, "code": registry.code, "measure": True}
            )
            await asyncio.wait_for(proc.communicate((data + "\n").encode()), 60)
            if proc.returncode:
                raise SystemExit(proc.returncode)


if __name__ == "__main__":
    asyncio.run(check())

"""Run from desktop_agent with the Flutter SDK available on PATH."""

import asyncio
import json
import shutil
import tempfile
from pathlib import Path
from unittest.mock import Mock, patch

from handlers.mouse import DOWN, MOVE, UP
from server.authentication import Registry, identity
from server.websocket_server import Agent


async def check():
    with tempfile.TemporaryDirectory() as folder:
        tls, pin = identity(Path(folder))
        registry = Registry(Path(folder))
        agent = Agent(registry)
        agent.mouse.send = Mock()
        async with agent.listen("127.0.0.1", 0, tls) as server:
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
            with patch("handlers.keyboard.send", side_effect=[True, False]) as emit:
                await asyncio.wait_for(proc.communicate((data + "\n").encode()), 60)
                if emit.call_count != 2:
                    raise RuntimeError("Keyboard delivery failed")
            if proc.returncode:
                raise SystemExit(proc.returncode)
            events = [call.args for call in agent.mouse.send.call_args_list]
            if events[0] != (DOWN,) or events[-1] != (UP,):
                raise RuntimeError("Drag boundary lost")
            moves = [event for event in events if event[0] == MOVE]
            if (
                len(moves) > 2
                or sum(e[1] for e in moves) != 50
                or sum(e[2] for e in moves) != -100
            ):
                raise RuntimeError("Pointer deltas lost")
            print("PASS: authenticated drag, coalesced movement and release")


if __name__ == "__main__":
    asyncio.run(check())

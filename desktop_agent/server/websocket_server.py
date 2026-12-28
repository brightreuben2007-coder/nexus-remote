import asyncio
import logging
import socket
import time
from ipaddress import ip_address

from gamepad.controller import Controller
from gamepad.vigem_backend import ViGEmBackend
from protocol.messages import encode, parse
from server.authentication import digest
from websockets.asyncio.server import serve
from websockets.exceptions import ConnectionClosed


class Agent:
    def __init__(self, registry, backend=None):
        self.controller = Controller(backend or ViGEmBackend())
        self.registry = registry
        self.clients = {}

    async def revoke(self, label):
        self.registry.revoke(label)
        for ws, name in list(self.clients.items()):
            if name == label:
                self.controller.release(ws)
                await ws.close(4003, "REVOKED")

    async def handle(self, ws):
        address = ip_address(ws.remote_address[0])
        if not address.is_private or ws.request.path != "/":
            await ws.close(1008)
            return
        try:
            kind, value = parse(await asyncio.wait_for(ws.recv(), 8))
            reply = {"pc": socket.gethostname()}
            if kind == "pair":
                token, label = self.registry.pair(value)
                reply["token"] = token
            elif kind == "auth":
                token = value
                label = self.registry.devices.get(digest(token))
                if not label:
                    raise PermissionError("UNAUTHORIZED")
            else:
                raise PermissionError("UNAUTHORIZED")
            self.clients[ws] = label
            await ws.send(encode("ready", device=label, **reply))
            start, count = time.monotonic(), 0
            last_seq = -1
            async for raw in ws:
                if time.monotonic() - start >= 1:
                    start, count = time.monotonic(), 0
                count += 1
                if count > 240 or digest(token) not in self.registry.devices:
                    await ws.close(1008)
                    return
                kind, value = parse(raw)
                if kind == "gamepad":
                    seq, state = value
                    if seq > last_seq:
                        last_seq = seq
                        try:
                            self.controller.apply(ws, state)
                        except RuntimeError:
                            await ws.close(4010, "NO_DRIVER")
                            return
                    continue
                if kind != "ping":
                    raise ValueError
                await ws.send(encode("pong"))
        except PermissionError as exc:
            reason = str(exc)
            if reason not in ("EXPIRED", "INVALID_CODE", "UNAUTHORIZED"):
                reason = "UNAVAILABLE"
            await ws.close(4003, reason)
        except (ValueError, RecursionError, TimeoutError):
            await ws.close(1008, "INVALID")
        except ConnectionClosed:
            pass
        finally:
            self.controller.release(ws)
            self.clients.pop(ws, None)

    def listen(self, host, port, context):
        logger = logging.getLogger("nexus.transport")
        logger.disabled = True
        return serve(
            self.handle,
            host,
            port,
            ssl=context,
            origins=[None],
            max_size=8192,
            max_queue=8,
            compression=None,
            logger=logger,
            ping_interval=15,
            ping_timeout=10,
            close_timeout=2,
        )

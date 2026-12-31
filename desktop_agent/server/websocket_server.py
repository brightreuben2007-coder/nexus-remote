import asyncio
import json
import logging
import socket
import time
from ipaddress import ip_address

from gamepad.controller import Controller
from gamepad.vigem_backend import ViGEmBackend
from handlers import keyboard, media
from handlers.launcher import Launcher
from handlers.mouse import Mouse
from handlers.screen import Sharing
from handlers.system import System
from handlers.transfers import Transfers
from protocol.messages import encode, parse
from server.authentication import digest
from server.network import permitted_pair, tailscale
from websockets.asyncio.server import serve
from websockets.exceptions import ConnectionClosed


class Agent:
    def __init__(self, registry, backend=None):
        self.controller = Controller(backend or ViGEmBackend())
        self.registry = registry
        self.clients = {}
        self.transfers = Transfers()
        self.file_clients = set()
        self.mouse = Mouse()
        self.sharing = Sharing(self.mouse)
        self.blocks = registry.path.with_name("screen-blocks.json")
        blocked = (
            set(json.loads(self.blocks.read_text())) if self.blocks.exists() else set()
        )
        for key, label in registry.devices.items():
            if key not in blocked and list(registry.devices.values()).count(label) == 1:
                self.sharing.permit(label, True)
        self.tail = None
        self.accent = None
        self.launcher = Launcher(registry.path.parent)

    def permit_screen(self, label, allowed):
        if list(self.registry.devices.values()).count(label) != 1:
            return
        self.sharing.permit(label, allowed)
        blocked = [
            key
            for key, name in self.registry.devices.items()
            if name not in self.sharing.allowed
        ]
        pending = self.blocks.with_suffix(".tmp")
        pending.write_text(json.dumps(blocked))
        pending.replace(self.blocks)

    async def revoke(self, label):
        self.registry.revoke(label)
        self.sharing.permit(label, False)
        for ws, name in list(self.clients.items()):
            if name == label:
                self.transfers.cancel(ws)
                self.controller.release(ws)
                self.mouse.release(ws)
                await ws.close(4003, "REVOKED")

    async def feedback(self, ws):
        previous = (0, 0)
        try:
            while ws in self.clients:
                current = (
                    self.controller.motors
                    if self.controller.feedback_target is ws
                    else (0, 0)
                )
                if current != previous or any(current):
                    await ws.send(encode("rumble", large=current[0], small=current[1]))
                    previous = current
                await asyncio.sleep(0.065)
        except ConnectionClosed:
            return

    async def handle(self, ws):
        sock = ws.transport.get_extra_info("socket")
        if sock is not None and not sock.getsockopt(
            socket.IPPROTO_TCP, socket.TCP_NODELAY
        ):
            sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        feedback = None
        pending = None
        scheduled = None

        def flush():
            nonlocal pending, scheduled
            if scheduled:
                scheduled.cancel()
                scheduled = None
            state, pending = pending, None
            if (
                state is None
                or ws not in self.clients
                or digest(token) not in self.registry.devices
            ):
                return
            try:
                self.controller.apply(ws, state)
            except RuntimeError:
                self.clients.pop(ws, None)
                asyncio.create_task(ws.close(4010, "NO_DRIVER"))

        address = ip_address(ws.remote_address[0])
        if (
            not permitted_pair(ip_address(ws.local_address[0]), address)
            or ws.request.path != "/"
        ):
            await ws.close(1008)
            return
        try:
            hello = await asyncio.wait_for(ws.recv(), 8)
            if len(hello.encode() if isinstance(hello, str) else hello) > 8192:
                await ws.close(1009)
                return
            kind, value = parse(hello)
            reply = {"pc": socket.gethostname()}
            if kind == "pair":
                token, label = self.registry.pair(value)
                self.sharing.permit(label, True)
                reply["token"] = token
            elif kind == "auth":
                token = value
                label = self.registry.devices.get(digest(token))
                if not label:
                    raise PermissionError("UNAUTHORIZED")
            else:
                raise PermissionError("UNAUTHORIZED")
            if self.tail and ws.request.headers.get_all("X-Nexus-Routes") == ["1"]:
                reply["tailscale"] = self.tail
            if ws.request.headers.get_all("X-Nexus-Viewer") == ["1"]:
                reply["viewer"] = True
            if ws.request.headers.get_all("X-Nexus-Files") == ["1"]:
                reply["files"] = True
                self.file_clients.add(ws)
            self.clients[ws] = label
            await ws.send(encode("ready", accent=True, device=label, **reply))
            start, count = time.monotonic(), 0
            last_seq = -1
            last_request = 0
            system = System()
            async for raw in ws:
                if time.monotonic() - start >= 1:
                    start, count = time.monotonic(), 0
                count += 1
                if count > 240 or digest(token) not in self.registry.devices:
                    await ws.close(1008)
                    return
                oversized = len(raw.encode() if isinstance(raw, str) else raw) > 8192
                if oversized and self.sharing.owner is not ws:
                    await ws.close(1009)
                    return
                kind, value = parse(raw)
                if kind in (
                    "files",
                    "keyboard",
                    "media",
                    "system",
                    "apps",
                    "accent",
                    "screen",
                ):
                    request, payload = value
                    if request <= last_request:
                        raise ValueError
                    last_request = request
                    result = None
                    if kind == "files":
                        if ws not in self.file_clients:
                            raise ValueError
                        result = await self.transfers.handle(ws, label, *payload)
                        success = True
                    elif kind == "screen":
                        result = await self.sharing.handle(ws, label, *payload)
                        success = True
                    elif kind == "accent":
                        self.accent = payload
                        success = True
                        result = {}
                    elif kind == "apps":
                        result = self.launcher.handle(*payload)
                        success = result is not None
                    elif kind in ("media", "system"):
                        handler = media if kind == "media" else system
                        result = await handler.handle(*payload)
                        if digest(token) not in self.registry.devices:
                            return
                        success = result is not None
                    else:
                        success = keyboard.send(payload)
                    reply = {
                        "v": 1,
                        "type": "response",
                        "request_id": str(request),
                        "success": success,
                    }
                    if result is not None:
                        reply["payload"] = result
                    if not success:
                        reply["error"] = {
                            "code": "INPUT_BLOCKED",
                            "message": "Check the focused window.",
                        }
                    if kind == "screen" and result.get("state") == "offer":
                        reply["type"] = "screen.offer"
                    encoded = json.dumps(reply, ensure_ascii=False)
                    if len(encoded.encode()) > (
                        65536 if reply["type"] == "screen.offer" else 8192
                    ):
                        raise ValueError
                    await ws.send(encoded)
                    continue
                if kind == "mouse":
                    seq, state = value
                    if seq > last_seq:
                        last_seq = seq
                        try:
                            self.mouse.apply(ws, state)
                        except OSError:
                            await ws.close(4011, "INPUT_BLOCKED")
                            return
                    continue
                if kind == "gamepad":
                    seq, state = value
                    if seq > last_seq:
                        last_seq = seq
                        pending = state
                        if scheduled is None:
                            scheduled = asyncio.get_running_loop().call_soon(flush)
                        if feedback is None:
                            feedback = asyncio.create_task(self.feedback(ws))
                    continue
                if kind != "ping":
                    raise ValueError
                flush()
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
            self.file_clients.discard(ws)
            self.transfers.cancel(ws)
            if self.sharing.owner is ws:
                self.sharing.stop()
            if scheduled:
                scheduled.cancel()
            if feedback:
                feedback.cancel()
            self.controller.release(ws)
            self.mouse.release(ws)
            self.clients.pop(ws, None)
            if feedback:
                await asyncio.gather(feedback, return_exceptions=True)

    def listen(self, host, port, context):
        hosts = [host] if isinstance(host, str) else host
        self.tail = next((h for h in hosts if tailscale(ip_address(h))), None)
        logger = logging.getLogger("nexus.transport")
        logger.disabled = True
        return serve(
            self.handle,
            host,
            port,
            ssl=context,
            origins=[None],
            max_size=65536,
            max_queue=1,
            compression=None,
            logger=logger,
            ping_interval=15,
            ping_timeout=10,
            close_timeout=2,
        )

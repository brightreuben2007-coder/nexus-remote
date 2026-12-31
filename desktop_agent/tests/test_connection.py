import base64
import hashlib
import json
import ssl
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock

from protocol.messages import encode, parse
from server.authentication import Registry, identity
from server.websocket_server import Agent
from websockets.asyncio.client import connect
from websockets.exceptions import ConnectionClosed, InvalidStatus

from tests.test_gamepad import frame


class Validation(unittest.TestCase):
    def test_invalid_frames(self):
        for raw in [
            b"binary",
            "[]",
            "x" * 8193,
            encode("ping", extra=True),
            encode("command"),
            encode("auth", token="x"),
            encode("pair", code=1),
            '{"v":true,"type":"ping","payload":{}}',
            '{"v":1,"type":"ping","payload":{},"extra":1}',
            '{"v":1,"v":1,"type":"ping","payload":{}}',
        ]:
            with self.assertRaises(ValueError):
                parse(raw)


class Connection(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name)
        tls, pin = identity(self.folder)
        self.assertEqual(pin, identity(self.folder)[1])
        self.registry = Registry(self.folder)
        self.backend = Mock()
        self.agent = Agent(self.registry, self.backend)
        self.addCleanup(self.agent.controller.close)
        server = await self.enterAsyncContext(self.agent.listen("127.0.0.1", 0, tls))
        self.url = f"wss://127.0.0.1:{server.sockets[0].getsockname()[1]}/"
        self.client = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        self.client.check_hostname = False
        self.client.load_verify_locations(str(self.folder / "identity.pem"))

    def open(self, **kwargs):
        return connect(self.url, ssl=self.client, proxy=None, **kwargs)

    async def rejected(self, raw, reason):
        async with self.open() as ws:
            await ws.send(raw)
            with self.assertRaises(ConnectionClosed):
                await ws.recv()
            self.assertEqual(ws.close_reason, reason)

    async def test_viewer_requires_pairing_and_respects_saved_block(self):
        start = json.dumps(
            {
                "v": 1,
                "type": "command",
                "action": "screen.start",
                "request_id": "1",
                "payload": {},
            }
        )
        await self.rejected(start, "UNAUTHORIZED")
        async with self.open(additional_headers={"X-Nexus-Viewer": "1"}) as ws:
            await ws.send(encode("pair", code=self.registry.code))
            ready = json.loads(await ws.recv())["payload"]
            self.assertTrue(ready["viewer"])
            label = ready["device"]
            self.assertIn(label, self.agent.sharing.allowed)
            self.assertIn(label, Agent(Registry(self.folder)).sharing.allowed)
            self.agent.permit_screen(label, False)
            self.assertNotIn(label, Agent(Registry(self.folder)).sharing.allowed)
            self.agent.sharing.indicate = Mock()
            await ws.send(start)
            self.assertEqual(json.loads(await ws.recv())["payload"]["state"], "denied")
            self.agent.sharing.indicate.assert_not_called()
            self.agent.permit_screen(label, True)
            await self.agent.revoke(ready["device"])
            self.assertFalse(self.agent.sharing.allowed)

    async def test_file_session(self):
        async with self.open(additional_headers={"X-Nexus-Files": "1"}) as ws:
            await ws.send(encode("pair", code=self.registry.code))
            ready = json.loads(await ws.recv())["payload"]
            self.assertTrue(ready["files"])
            manager = self.agent.transfers
            owner = next(iter(self.agent.file_clients))
            request = 0

            async def call(op, **data):
                nonlocal request
                request += 1
                message = json.dumps(
                    {
                        "v": 1,
                        "type": "command",
                        "action": "files." + op,
                        "request_id": str(request),
                        "payload": data,
                    }
                )
                self.assertLess(len(message.encode()), 8192)
                await ws.send(message)
                response = await ws.recv()
                self.assertLess(len(response.encode()), 8192)
                return json.loads(response)["payload"]

            content = bytes(range(256)) * 22
            manager.offer(owner, ready["device"], "demo.bin", content)
            offer = await call("poll")
            key = offer["id"]
            await call("accept", id=key)
            block = await call("pull", id=key, offset=0)
            self.assertEqual(base64.b64decode(block["data"]), content)
            await call("finish", id=key)
            reply = await call(
                "offer",
                name="copy.bin",
                size=len(content),
                sha256=hashlib.sha256(content).hexdigest(),
            )
            destination = self.folder / "copy.bin"
            manager.accept(manager.job, destination)
            await call("push", id=reply["id"], data=block["data"], offset=0)
            self.assertEqual((await call("finish", id=reply["id"]))["state"], "done")
            self.assertEqual(destination.read_bytes(), content)
            manager.offer(owner, ready["device"], "more.bin", content)
            self.assertIsNotNone(manager.job)
            await self.agent.revoke(ready["device"])
            self.assertIsNone(manager.job)

    async def test_route_negotiation(self):
        self.agent.tail = "100.64.0.9"
        async with self.open() as ws:
            await ws.send(encode("pair", code=self.registry.code))
            reply = json.loads(await ws.recv())["payload"]
            self.assertNotIn("tailscale", reply)
        async with self.open(additional_headers={"X-Nexus-Routes": "1"}) as ws:
            await ws.send(encode("auth", token=reply["token"]))
            saved = json.loads(await ws.recv())["payload"]
            self.assertEqual(saved["tailscale"], self.agent.tail)
            self.assertNotIn("token", saved)

    async def test_accent_sync(self):
        command = {
            "v": 1,
            "type": "command",
            "request_id": "1",
            "action": "appearance.accent",
            "payload": {"rgb": "439AFF"},
        }
        async with self.open() as ws:
            await ws.send(encode("pair", code=self.registry.code))
            self.assertTrue(json.loads(await ws.recv())["payload"]["accent"])
            await ws.send(json.dumps(command))
            self.assertTrue(json.loads(await ws.recv())["success"])
            self.assertEqual(self.agent.accent, "#439AFF")
        for rgb in ("000000", "ffffff", "blue", None, "00ff001"):
            command["payload"]["rgb"] = rgb
            with self.assertRaises(ValueError):
                parse(json.dumps(command))

    async def test_pair_restart_revoke(self):
        pair = encode("pair", code=self.registry.code)
        async with self.open() as ws:
            await ws.send(pair)
            data = json.loads(await ws.recv())["payload"]
        await self.rejected(pair, "EXPIRED")
        self.assertNotIn(data["token"], self.registry.path.read_text())
        self.agent.registry = Registry(self.folder)
        auth = encode("auth", token=data["token"])
        async with self.open() as ws:
            await ws.send(auth)
            self.assertEqual(json.loads(await ws.recv())["type"], "ready")
            await ws.send(encode("ping"))
            self.assertEqual(await ws.recv(), encode("pong"))
            await self.agent.revoke(data["device"])
            await ws.wait_closed()
            self.assertEqual(ws.close_reason, "REVOKED")
        await self.rejected(auth, "UNAUTHORIZED")

    async def test_denials(self):
        with self.assertRaises(InvalidStatus):
            async with self.open(origin="https://example.com"):
                self.fail()
        await self.rejected(encode("ping"), "UNAUTHORIZED")
        await self.rejected(encode("auth", token="A" * 43), "UNAUTHORIZED")
        self.registry.expires = 0
        await self.rejected(encode("pair", code=self.registry.code), "EXPIRED")

    async def test_secure_stream(self):
        await self.rejected(frame(1), "UNAUTHORIZED")
        self.backend.connect.assert_not_called()
        async with self.open() as ws:
            await ws.send(encode("pair", code=self.registry.code))
            token = json.loads(await ws.recv())["payload"]["token"]
            for seq in [3, 3, 2, 5]:
                await ws.send(frame(seq, lt=seq / 10))
            await ws.send(encode("ping"))
            self.assertEqual(await ws.recv(), encode("pong"))
            self.assertEqual(self.backend.set_state.call_args.args[0]["lt"], 0.5)
            self.assertLessEqual(self.backend.set_state.call_count, 2)
            count = self.backend.set_state.call_count
        async with self.open() as ws:
            await ws.send(encode("auth", token=token))
            await ws.recv()
            self.backend.reset.assert_called()
            await ws.send(frame(0))
            await ws.send(encode("ping"))
            await ws.recv()
            self.assertEqual(self.backend.set_state.call_count, count + 1)

    async def test_app_ids_only_after_auth(self):
        raw = json.dumps(
            {
                "v": 1,
                "type": "command",
                "action": "apps.list",
                "request_id": "1",
                "payload": {},
            }
        )
        await self.rejected(raw, "UNAUTHORIZED")
        async with self.open() as ws:
            await ws.send(encode("pair", code=self.registry.code))
            await ws.recv()
            await ws.send(raw)
            self.assertEqual(json.loads(await ws.recv())["payload"], {"apps": []})

    async def test_media_only_after_auth(self):
        from unittest.mock import patch

        from tests.test_media import frame as media_frame

        raw = media_frame("volume", level=25)
        with patch(
            "handlers.media.handle", return_value={"volume": 25, "muted": False}
        ) as apply:
            await self.rejected(raw, "UNAUTHORIZED")
            apply.assert_not_called()
            async with self.open() as ws:
                await ws.send(encode("pair", code=self.registry.code))
                await ws.recv()
                await ws.send(raw)
                self.assertEqual(json.loads(await ws.recv())["payload"]["volume"], 25)
                await ws.send(raw)
                with self.assertRaises(ConnectionClosed):
                    await ws.recv()
            apply.assert_awaited_once()

    async def test_keyboard_auth_and_replay(self):
        from unittest.mock import patch

        from tests.test_keyboard import command

        raw = command({"key": "tab", "modifiers": ["alt"]})
        with patch("handlers.keyboard.send", return_value=True) as emit:
            await self.rejected(raw, "UNAUTHORIZED")
            emit.assert_not_called()
            async with self.open() as ws:
                await ws.send(encode("pair", code=self.registry.code))
                await ws.recv()
                await ws.send(raw)
                self.assertTrue(json.loads(await ws.recv())["success"])
                await ws.send(raw)
                with self.assertRaises(ConnectionClosed):
                    await ws.recv()
            emit.assert_called_once()

    async def test_mouse_auth_sequence_and_disconnect(self):
        from handlers.mouse import DOWN, UP

        from tests.test_mouse import mouse_frame

        emit = Mock()
        self.agent.mouse.send = emit
        await self.rejected(mouse_frame(1, "down"), "UNAUTHORIZED")
        emit.assert_not_called()
        async with self.open() as ws:
            await ws.send(encode("pair", code=self.registry.code))
            await ws.recv()
            await ws.send(mouse_frame(3, "down"))
            await ws.send(mouse_frame(2, "up"))
            await ws.send(encode("ping"))
            self.assertEqual(await ws.recv(), encode("pong"))
            emit.assert_called_once_with(DOWN)
        async with self.open():
            emit.assert_called_with(UP)

    async def test_rumble_and_stop(self):
        import asyncio

        async with self.open() as ws:
            await ws.send(encode("pair", code=self.registry.code))
            await ws.recv()
            await ws.send(frame(1))
            await ws.send(encode("ping"))
            self.assertEqual(await ws.recv(), encode("pong"))
            notify = self.backend.connect.call_args.args[0]
            await asyncio.to_thread(notify, 120, 45)
            self.assertEqual(
                await asyncio.wait_for(ws.recv(), 1),
                encode("rumble", large=120, small=45),
            )
            notify(0, 0)
            self.assertEqual(
                await asyncio.wait_for(ws.recv(), 1), encode("rumble", large=0, small=0)
            )

    async def test_code_rotation_and_limit(self):
        old = self.registry.code
        self.registry.refresh()
        current = self.registry.code
        for _ in range(5):
            await self.rejected(encode("pair", code=old), "INVALID_CODE")
        await self.rejected(encode("pair", code=current), "EXPIRED")

    async def test_oversize(self):
        async with self.open() as ws:
            await ws.send("x" * 8193)
            await ws.wait_closed()
            self.assertEqual(ws.close_code, 1009)

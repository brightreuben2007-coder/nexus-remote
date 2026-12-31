import base64
import hashlib
import json
import tempfile
import unittest
from pathlib import Path

from handlers.transfers import CHUNK, LIMIT, Transfers, valid_name
from protocol.messages import parse

from tests.test_screen import command


class TransferTests(unittest.IsolatedAsyncioTestCase):
    def setUp(self):
        self.files = Transfers()
        self.owner = object()
        self.payload = bytes(range(256)) * 24
        self.details = {
            "name": "test.bin",
            "size": len(self.payload),
            "sha256": hashlib.sha256(self.payload).hexdigest(),
        }
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.path = Path(temp.name) / "output.bin"

    async def call(self, action, **data):
        if action not in ("offer", "poll"):
            data["id"] = self.files.job.id
        raw = command("files." + action, data)
        kind, (_, args) = parse(raw)
        self.assertEqual(kind, "files")
        self.assertLess(len(raw.encode()), 8192)
        return await self.files.handle(self.owner, "phone", *args)

    def test_invalid(self):
        for name in (
            "..",
            "",
            r"C:\boot",
            "/test",
            "abc:b",
            "CON.txt",
            "x.",
            "a\u202etxt",
        ):
            self.assertFalse(valid_name(name))
        for data in (
            {"size": LIMIT + 1},
            {"size": True},
            {"sha256": "x"},
            {"path": "foo"},
        ):
            with self.assertRaises(ValueError):
                parse(command("files.offer", self.details | data))
        with self.assertRaises(ValueError):
            parse(command("files.push", {"id": "a" * 32, "data": "?", "offset": 0}))

    async def test_receive(self):
        await self.call("offer", **self.details)
        job = self.files.job
        self.assertEqual(
            await self.files.handle(object(), "phone", "poll", {}), {"state": "idle"}
        )
        self.assertEqual(
            (await self.call("push", offset=0, data="YWJj"))["state"], "blocked"
        )
        self.files.accept(job, self.path)
        self.assertEqual((await self.call("finish"))["state"], "blocked")
        self.assertEqual(
            (await self.call("push", offset=1, data="YWJj"))["state"], "blocked"
        )
        for offset in range(0, len(self.payload), CHUNK):
            block = base64.b64encode(self.payload[offset : offset + CHUNK]).decode()
            await self.call("push", offset=offset, data=block)
        self.assertFalse(self.path.exists())
        self.assertEqual((await self.call("finish"))["state"], "done")
        self.assertEqual(self.path.read_bytes(), self.payload)

    async def test_no_overwrite_or_invalid_digest(self):
        for bad in (True, False):
            if not bad:
                self.path.write_bytes(b"keep")
            await self.call(
                "offer",
                name="test",
                size=0,
                sha256="0" * 64 if bad else hashlib.sha256(b"").hexdigest(),
            )
            self.files.accept(self.files.job, self.path)
            self.assertEqual((await self.call("finish"))["state"], "failed")
            self.assertEqual(self.path.exists(), not bad)
        self.assertEqual(self.path.read_bytes(), b"keep")

    async def test_send(self):
        self.files.offer(self.owner, "phone", "hello", self.payload)
        self.assertTrue((await self.call("poll"))["toPhone"])
        self.assertEqual((await self.call("pull", offset=0))["state"], "blocked")
        await self.call("accept")
        content = bytearray()
        while len(content) < len(self.payload):
            result = await self.call("pull", offset=len(content))
            self.assertLess(len(json.dumps(result)) + 200, 8192)
            content.extend(base64.b64decode(result["data"]))
        self.assertEqual(content, self.payload)
        self.assertEqual((await self.call("finish"))["state"], "done")

    async def test_cancel_expiry_and_other_socket(self):
        await self.call("offer", **self.details)
        self.files.cancel(object())
        self.assertIsNotNone(self.files.job)
        self.files.job.deadline = 0
        self.assertEqual(await self.call("poll"), {"state": "idle"})
        await self.call("offer", **self.details)
        await self.call("cancel")
        self.assertIsNone(self.files.job)

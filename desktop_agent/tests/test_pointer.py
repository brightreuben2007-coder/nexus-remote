import asyncio
import time
import unittest
from types import SimpleNamespace
from unittest.mock import AsyncMock, Mock, patch

from handlers.mouse import DOWN, UP, WHEEL, Mouse
from handlers.screen import Desktop, Sharing
from protocol.messages import parse

from tests.test_screen import command


class PointerTest(unittest.IsolatedAsyncioTestCase):
    def test_pointer_schema(self):
        valid = {"op": "left", "monitor": 0, "x": 0.1, "y": 1}
        self.assertEqual(parse(command("screen.pointer", valid))[0], "screen")
        for bad in [
            {"x": float("nan")},
            {"y": True},
            {"x": -0.1},
            {"y": 1.01},
            {"monitor": 16},
            {"monitor": False},
            {"op": "scroll", "dy": 17},
            {"op": "hold"},
            {"op": "key"},
        ]:
            with self.assertRaises(ValueError):
                parse(command("screen.pointer", valid | bad))

    async def test_control_scope_and_release(self):
        mouse = Mouse(Mock(), Mock())
        share = Sharing(mouse)
        share.owner = object()
        share.label = "A"
        share.indicate = Mock()
        share.permit("A", True)
        share.peer = SimpleNamespace(
            signalingState="stable", connectionState="connected", close=AsyncMock()
        )
        track = share.track = Desktop()
        track.frames = 1
        track.settings = (1, 720, 30)
        share.deadline = time.monotonic() + 10
        displays = [
            {"left": 0, "top": 0, "width": 1920, "height": 1080},
            {"left": -2560, "top": -200, "width": 2560, "height": 1440},
        ]
        point = {"monitor": 1, "x": 0, "y": 1}

        async def send(op, **fields):
            return await share.handle(
                share.owner, "A", "screen.pointer", {"op": op, **fields}
            )

        self.assertEqual((await send("left", **point))["state"], "view")
        with patch("handlers.screen.displays", return_value=displays):
            await send("enable")
        await share.handle(object(), "A", "screen.pointer", point | {"op": "left"})
        mouse.place.assert_not_called()
        await send("double", **point)
        mouse.place.assert_called_with(-2560, 1239)
        self.assertEqual(mouse.send.call_count, 2)
        await send("scroll", dy=-1, **point)
        mouse.send.assert_called_with(WHEEL, 0, 0, -120)
        await send("down", **point)
        mouse.send.assert_called_with(DOWN)
        await send("move", monitor=1, x=1, y=0)
        mouse.place.assert_called_with(-1, -200)
        await send("cancel")
        mouse.send.assert_called_with(UP)
        await send("down", **point)
        await send("disable")
        self.assertIsNone(mouse.owner)
        with patch("handlers.screen.displays", return_value=displays):
            await send("enable")
        await send("down", **point)
        share.stop()
        mouse.send.assert_called_with(UP)
        self.assertIsNone(mouse.owner)
        await asyncio.gather(*share.closing)

import asyncio
import ctypes
import json
import unittest
from unittest.mock import Mock

from handlers.mouse import DOWN, MOVE, UP, WHEEL, Input, Mouse
from protocol.messages import parse


def mouse_frame(seq, op, **values):
    return json.dumps(
        {"v": 1, "type": "mouse", "seq": seq, "payload": {"op": op, **values}}
    )


class MouseTests(unittest.IsolatedAsyncioTestCase):
    def test_validation(self):
        for raw in (
            mouse_frame(True, "up"),
            mouse_frame(-1, "down"),
            mouse_frame(2, "move", dx=0, dy=False),
            mouse_frame(3, "move", dx=4097, dy=0),
            mouse_frame(4, "move", dx=1),
            mouse_frame(5, "scroll", dy=-17),
            mouse_frame(6, "left", extra=1),
            mouse_frame(7, "open"),
        ):
            with self.assertRaises(ValueError):
                parse(raw)
        self.assertEqual(
            ctypes.sizeof(Input), 40 if ctypes.sizeof(ctypes.c_void_p) == 8 else 28
        )

    async def test_pointer(self):
        emit = Mock()
        mouse = Mouse(emit)
        sender = object()
        mouse.apply(sender, {"op": "move", "dx": 10, "dy": -5})
        emit.assert_called_with(MOVE, 10, -5)
        mouse.apply(sender, {"op": "scroll", "dy": -2})
        emit.assert_called_with(WHEEL, 0, 0, -240)
        mouse.apply(sender, {"op": "down"})
        mouse.apply(object(), {"op": "up"})
        emit.assert_called_with(DOWN)
        mouse.apply(sender, {"op": "hold"})
        await asyncio.sleep(0.35)
        emit.assert_called_with(UP)
        self.assertIsNone(mouse.owner)

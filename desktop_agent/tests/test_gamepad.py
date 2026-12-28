import json
import time
import unittest
from unittest.mock import Mock

from gamepad.controller import Controller
from gamepad.vigem_backend import BUTTONS, ViGEmBackend
from protocol.messages import parse

STATE = {
    "lx": -0.5,
    "ly": 1,
    "rx": 0,
    "ry": -1,
    "lt": 0.4,
    "rt": 1,
    "buttons": ["a", "rb"],
}


def frame(seq, **changes):
    return json.dumps(
        {"v": 1, "type": "gamepad", "seq": seq, "payload": {**STATE, **changes}}
    )


class GamepadTests(unittest.TestCase):
    def test_strict_snapshot(self):
        self.assertEqual(parse(frame(1)), ("gamepad", (1, STATE)))
        for raw in [
            frame(-1),
            frame(True),
            frame(1, lx=True),
            frame(2, ly=1.01),
            frame(3, rx=float("nan")),
            frame(4, lt=-1),
            frame(5, rt=2),
            frame(6, buttons=["a", "a"]),
            frame(7, buttons=["invalid"]),
            frame(8, buttons=[{}]),
            frame(9, extra=True),
        ]:
            with self.assertRaises(ValueError):
                parse(raw)

    def test_mapping(self):
        pad = ViGEmBackend()
        pad.pad = Mock()
        pad.keys = BUTTONS
        pad.set_state({**STATE, "buttons": list(BUTTONS)})
        pad.pad.reset.assert_called_once()
        pad.pad.left_joystick_float.assert_called_once_with(-0.5, 1)
        pad.pad.right_joystick_float.assert_called_once_with(0, -1)
        pad.pad.left_trigger_float.assert_called_once_with(0.4)
        pad.pad.right_trigger_float.assert_called_once_with(1)
        self.assertEqual(pad.pad.press_button.call_count, 15)
        pad.pad.update.assert_called_once()

    def test_owner_and_timeout(self):
        backend = Mock()
        controller = Controller(backend)
        self.addCleanup(controller.close)
        a, b = object(), object()
        controller.apply(a, STATE)
        controller.apply(b, STATE)
        backend.set_state.assert_called_once()
        controller.release(b)
        backend.reset.assert_not_called()
        time.sleep(0.38)
        backend.reset.assert_called_once()
        controller.apply(b, STATE)
        controller.release(b)
        self.assertEqual(backend.reset.call_count, 2)

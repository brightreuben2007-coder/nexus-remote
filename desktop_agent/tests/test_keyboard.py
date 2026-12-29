import ctypes
import json
import unittest
from unittest.mock import Mock

from handlers.keyboard import EXTENDED, UNICODE, UP, Input, events, send
from protocol.messages import parse


def command(payload, request="1"):
    return json.dumps(
        {
            "v": 1,
            "type": "command",
            "request_id": request,
            "action": "keyboard.text" if "text" in payload else "keyboard.key",
            "payload": payload,
        }
    )


class KeyboardTests(unittest.TestCase):
    def test_schema(self):
        for payload in [
            {"text": ""},
            {"text": "a" * 513},
            {"text": "\x00"},
            {"text": "\ud800"},
            {"text": "a", "extra": 1},
            {"key": "invalid", "modifiers": []},
            {"key": "tab", "modifiers": ["ctrl", "ctrl"]},
            {"key": "tab", "modifiers": ["extra"]},
            {"key": [], "modifiers": []},
        ]:
            with self.assertRaises(ValueError):
                parse(command(payload))
        self.assertEqual(parse(command({"text": "😀" * 256}))[0], "keyboard")

    def test_unicode(self):
        self.assertEqual(
            ctypes.sizeof(Input), 40 if ctypes.sizeof(ctypes.c_void_p) == 8 else 28
        )
        batch = events({"text": "é😀"})
        self.assertEqual([item[1] for item in batch[::2]], [233, 0xD83D, 0xDE00])
        self.assertEqual([item[2] for item in batch], [UNICODE, UNICODE | UP] * 3)
        self.assertEqual(
            events({"text": "\n\t"}), [(13, 0, 0), (13, 0, UP), (9, 0, 0), (9, 0, UP)]
        )

    def test_shortcuts(self):
        self.assertEqual(
            events({"key": "r", "modifiers": ["win"]}),
            [(91, 0, EXTENDED), (82, 0, 0), (82, 0, UP), (91, 0, EXTENDED | UP)],
        )
        for key, mod, code, modifier in [
            ("esc", "ctrl", 27, 17),
            ("c", "ctrl", 67, 17),
            ("v", "ctrl", 86, 17),
            ("tab", "alt", 9, 18),
            ("f12", "shift", 123, 16),
        ]:
            self.assertEqual(
                events({"key": key, "modifiers": [mod]}),
                [(modifier, 0, 0), (code, 0, 0), (code, 0, UP), (modifier, 0, UP)],
            )
        self.assertEqual(events({"key": "left", "modifiers": []})[0], (37, 0, EXTENDED))

    def test_partial_send_releases_in_reverse(self):
        emit = Mock(side_effect=[2, 1, 1])
        self.assertFalse(send({"key": "a", "modifiers": ["ctrl", "shift"]}, emit))
        self.assertEqual(
            [c.args[0] for c in emit.call_args_list[1:]], [[(16, 0, UP)], [(17, 0, UP)]]
        )

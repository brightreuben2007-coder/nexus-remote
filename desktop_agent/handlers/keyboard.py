"""Send a complete Unicode edit or shortcut in one Windows input batch."""

import ctypes as c
from ctypes import wintypes as w

from handlers.mouse import MouseInput

MODIFIERS = {"ctrl": 17, "alt": 18, "shift": 16, "win": 91}
KEYS = {
    "backspace": 8,
    "tab": 9,
    "enter": 13,
    "esc": 27,
    "space": 32,
    "home": 36,
    "end": 35,
    "delete": 46,
    "left": 37,
    "up": 38,
    "right": 39,
    "down": 40,
    **{f"f{i}": 111 + i for i in range(1, 13)},
    **{ch: ord(ch.upper()) for ch in "abcdefghijklmnopqrstuvwxyz0123456789"},
}
EXTENDED, UP, UNICODE = 1, 2, 4


class KeyInput(c.Structure):
    _fields_ = [
        ("vk", w.WORD),
        ("scan", w.WORD),
        ("flags", w.DWORD),
        ("time", w.DWORD),
        ("extra", c.c_size_t),
    ]


class Event(c.Union):
    _fields_ = [("key", KeyInput), ("mouse", MouseInput)]


class Input(c.Structure):
    _fields_ = [("type", w.DWORD), ("event", Event)]


def chord(key, modifiers):
    codes = [MODIFIERS[m] for m in modifiers] + [KEYS[key]]
    presses = [
        (code, 0, EXTENDED if code in (35, 36, 37, 38, 39, 40, 46, 91) else 0)
        for code in codes
    ]
    return presses + [(vk, scan, flags | UP) for vk, scan, flags in reversed(presses)]


def events(payload):
    if "text" not in payload:
        return chord(payload["key"], payload["modifiers"])
    result = []
    for char in payload["text"]:
        if char in ("\n", "\t"):
            result.extend(chord("enter" if char == "\n" else "tab", []))
            continue
        raw = char.encode("utf-16-le")
        for index in range(0, len(raw), 2):
            unit = int.from_bytes(raw[index : index + 2], "little")
            result.extend([(0, unit, UNICODE), (0, unit, UNICODE | UP)])
    return result


def inject(batch):
    native = (Input * len(batch))(
        *(Input(1, Event(key=KeyInput(*event))) for event in batch)
    )
    return c.windll.user32.SendInput(len(native), native, c.sizeof(Input))


def send(payload, emit=inject):
    batch = events(payload)
    count = emit(batch)
    if count == len(batch):
        return True
    held = []
    for vk, scan, flags in batch[:count]:
        if flags & UP:
            held.pop()
        else:
            held.append((vk, scan, flags | UP))
    for release in reversed(held):
        emit([release])
    return False

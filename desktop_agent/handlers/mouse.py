"""Relative and physical mouse events for the current Windows desktop."""

import asyncio
import ctypes as c
from ctypes import wintypes as w


class MouseInput(c.Structure):
    _fields_ = [
        ("dx", w.LONG),
        ("dy", w.LONG),
        ("mouseData", w.DWORD),
        ("dwFlags", w.DWORD),
        ("time", w.DWORD),
        ("dwExtraInfo", c.c_size_t),
    ]


class Input(c.Structure):
    # MOUSEINPUT is the largest member of the native INPUT union.
    _fields_ = [("type", w.DWORD), ("mi", MouseInput)]


MOVE, DOWN, UP, RIGHT_DOWN, RIGHT_UP, WHEEL = 1, 2, 4, 8, 16, 0x800


def inject(flags, dx=0, dy=0, data=0):
    event = Input(0, MouseInput(dx, dy, data, flags, 0, 0))
    if c.windll.user32.SendInput(1, c.byref(event), c.sizeof(event)) != 1:
        raise OSError("Windows declined pointer input")


def position(x, y):
    if not c.windll.user32.SetPhysicalCursorPos(x, y):
        raise OSError("Windows declined cursor positioning")


class Mouse:
    def __init__(self, send=inject, place=position):
        self.send = send
        self.place = place
        self.owner = self.timer = None

    def screen(self, sender, monitor, event):
        op = event["op"]
        if self.owner is not None and self.owner is not sender:
            return False
        if op == "hold":
            if self.owner is not sender:
                return False
            self.apply(sender, event)
            return True
        if op in ("move", "up") and self.owner is not sender:
            return False
        x = monitor["left"] + round(event["x"] * (monitor["width"] - 1))
        y = monitor["top"] + round(event["y"] * (monitor["height"] - 1))
        try:
            self.place(x, y)
            if op == "move":
                self.apply(sender, {"op": "hold"})
            elif op == "double":
                for _ in range(2):
                    self.apply(sender, {"op": "left"})
            else:
                self.apply(sender, event)
        except OSError:
            self.release(sender)
            raise
        return True

    def release(self, sender):
        if self.owner is not sender:
            return
        if self.timer:
            self.timer.cancel()
        try:
            self.send(UP)
        except OSError:
            self.timer = asyncio.get_running_loop().call_later(
                0.1, self.release, sender
            )
            return
        self.owner = self.timer = None

    def apply(self, sender, state):
        if self.owner is not None and self.owner is not sender:
            return
        op = state["op"]
        if op == "up":
            self.release(sender)
            return
        if op == "down" and self.owner is None:
            self.send(DOWN)
            self.owner = sender
        elif op in ("left", "right") and self.owner is None:
            self.send(DOWN | UP if op == "left" else RIGHT_DOWN | RIGHT_UP)
        elif op == "move":
            self.send(MOVE, state["dx"], state["dy"])
        elif op == "scroll":
            self.send(WHEEL, 0, 0, state["dy"] * 120)
        if self.owner is sender:
            if self.timer:
                self.timer.cancel()
            self.timer = asyncio.get_running_loop().call_later(
                0.3, self.release, sender
            )

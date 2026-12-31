import json
import re

from handlers.keyboard import KEYS, MODIFIERS
from handlers.system import POWER
from handlers.transfers import validate as validate_transfer

BUTTONS = {
    "a",
    "b",
    "x",
    "y",
    "lb",
    "rb",
    "ls",
    "rs",
    "start",
    "back",
    "guide",
    "up",
    "down",
    "left",
    "right",
}


def snapshot(msg):
    if msg.keys() != {"v", "type", "seq", "payload"}:
        raise ValueError
    seq, state = msg["seq"], msg["payload"]
    if type(seq) is not int or not 0 <= seq < 2**63:
        raise ValueError
    if "model" in state and state["model"] not in ("dualshock4", "dualsense", "ns2pro"):
        raise ValueError
    if state.keys() - {"model"} != {"lx", "ly", "rx", "ry", "lt", "rt", "buttons"}:
        raise ValueError
    for axis in ("lx", "ly", "rx", "ry", "lt", "rt"):
        low = 0 if axis in ("lt", "rt") else -1
        if type(state[axis]) not in (int, float) or not low <= state[axis] <= 1:
            raise ValueError
    keys = state["buttons"]
    if not isinstance(keys, list) or any(
        not isinstance(k, str) or k not in BUTTONS for k in keys
    ):
        raise ValueError
    if len(keys) != len(set(keys)):
        raise ValueError
    return "gamepad", (seq, state)


def unique(pairs):
    result = dict(pairs)
    if len(result) != len(pairs):
        raise ValueError
    return result


def parse(raw):
    if not isinstance(raw, str) or len(raw.encode()) > 65536:
        raise ValueError
    msg = json.loads(raw, object_pairs_hook=unique)
    if not isinstance(msg, dict) or not {"v", "type", "payload"} <= msg.keys():
        raise ValueError
    kind, data = msg["type"], msg["payload"]
    if type(msg["v"]) is not int or msg["v"] != 1 or not isinstance(data, dict):
        raise ValueError
    if len(raw.encode()) > 8192 and not (
        kind == "command" and msg.get("action") == "screen.answer"
    ):
        raise ValueError
    if kind == "gamepad":
        return snapshot(msg)
    if kind == "command":
        if msg.keys() != {"v", "type", "action", "payload", "request_id"}:
            raise ValueError
        request = msg["request_id"]
        if not isinstance(request, str) or not re.fullmatch(
            "[1-9][0-9]{0,14}", request
        ):
            raise ValueError
        action = msg["action"]
        if isinstance(action, str) and action.startswith("files."):
            return "files", (int(request), validate_transfer(action[6:], data))
        if action in (
            "screen.start",
            "screen.stop",
            "screen.answer",
            "screen.live",
            "screen.list_monitors",
            "screen.configure",
            "screen.pointer",
        ):
            if action == "screen.pointer":
                op = data.get("op")
                if op in ("enable", "disable", "cancel", "hold"):
                    if data.keys() != {"op"}:
                        raise ValueError
                else:
                    expected = {"op", "monitor", "x", "y"}
                    if op == "scroll":
                        expected.add("dy")
                        if (
                            type(data.get("dy")) is not int
                            or not 1 <= abs(data["dy"]) <= 16
                        ):
                            raise ValueError
                    if (
                        op
                        not in (
                            "left",
                            "double",
                            "right",
                            "down",
                            "move",
                            "up",
                            "scroll",
                        )
                        or data.keys() != expected
                        or type(data["monitor"]) is not int
                        or not 0 <= data["monitor"] < 16
                        or any(
                            type(data[k]) not in (int, float) or not 0 <= data[k] <= 1
                            for k in ("x", "y")
                        )
                    ):
                        raise ValueError
            elif action == "screen.configure":
                if (
                    data.keys() != {"monitor", "height", "fps"}
                    or any(type(v) is not int for v in data.values())
                    or data["height"] not in (540, 720, 1080)
                    or data["fps"] not in (15, 24, 30, 60)
                    or (data["fps"] == 60 and data["height"] > 720)
                    or not 0 <= data["monitor"] < 16
                ):
                    raise ValueError
            elif action == "screen.answer":
                if (
                    data.keys() != {"sdp"}
                    or not isinstance(data["sdp"], str)
                    or not data["sdp"].startswith("v=0")
                ):
                    raise ValueError
            elif data:
                raise ValueError
            return "screen", (int(request), (action, data))
        if action == "appearance.accent":
            rgb = data.get("rgb")
            if (
                data.keys() != {"rgb"}
                or not isinstance(rgb, str)
                or not re.fullmatch("[0-9A-Fa-f]{6}", rgb)
                or rgb.upper() in ("000000", "FFFFFF")
            ):
                raise ValueError
            return "accent", (int(request), "#" + rgb.upper())
        if action in ("apps.list", "apps.open"):
            if action == "apps.list":
                if data:
                    raise ValueError
            elif (
                data.keys() != {"id"}
                or not isinstance(data["id"], str)
                or not re.fullmatch("[0-9a-f]{16}", data["id"])
            ):
                raise ValueError
            return "apps", (int(request), (action, data))
        if action in ("system.status", "system.prepare", "system.confirm"):
            if action == "system.status":
                if data:
                    raise ValueError
            else:
                fields = (
                    {"choice"}
                    if action == "system.prepare"
                    else {"choice", "confirmation"}
                )
                if data.keys() != fields or data["choice"] not in POWER:
                    raise ValueError
                if action == "system.confirm" and (
                    not isinstance(data["confirmation"], str)
                    or not re.fullmatch("[0-9a-f]{32}", data["confirmation"])
                ):
                    raise ValueError
            return "system", (int(request), (action, data))
        if action in (
            "media.status",
            "media.next",
            "media.previous",
            "media.play_pause",
            "media.volume",
            "media.brightness",
            "media.mute",
        ):
            if action in ("media.volume", "media.brightness"):
                if (
                    data.keys() != {"level"}
                    or type(data["level"]) is not int
                    or not 0 <= data["level"] <= 100
                ):
                    raise ValueError
            elif action == "media.mute":
                if data.keys() != {"muted"} or type(data["muted"]) is not bool:
                    raise ValueError
            elif data:
                raise ValueError
            return "media", (int(request), (action, data))
        if msg["action"] == "keyboard.text" and data.keys() == {"text"}:
            text = data["text"]
            if (
                not isinstance(text, str)
                or not 1 <= len(text.encode("utf-16-le")) <= 1024
            ):
                raise ValueError
            if any(ord(ch) < 32 and ch not in "\n\t" for ch in text):
                raise ValueError
        elif msg["action"] == "keyboard.key" and data.keys() == {"key", "modifiers"}:
            key, mods = data["key"], data["modifiers"]
            if not isinstance(key, str) or key not in KEYS:
                raise ValueError
            if (
                not isinstance(mods, list)
                or len(mods) > 4
                or any(not isinstance(m, str) or m not in MODIFIERS for m in mods)
                or len(set(mods)) != len(mods)
            ):
                raise ValueError
        else:
            raise ValueError
        return "keyboard", (int(request), data)
    if kind == "mouse":
        if msg.keys() != {"v", "type", "seq", "payload"}:
            raise ValueError
        seq = msg["seq"]
        if type(seq) is not int or not 0 <= seq < 2**63:
            raise ValueError
        op = data.get("op")
        if op not in ("move", "scroll", "left", "right", "down", "up", "hold"):
            raise ValueError
        axes = ("dx", "dy") if op == "move" else ("dy",) if op == "scroll" else ()
        limit = 4096 if op == "move" else 16
        if data.keys() != {"op", *axes} or any(
            type(data[k]) is not int or abs(data[k]) > limit for k in axes
        ):
            raise ValueError
        return kind, (seq, data)
    if len(msg) != 3:
        raise ValueError
    if kind == "ping" and not data:
        return kind, None
    if kind == "pair":
        field, pattern = "code", r"[0-9a-f]{16}"
    elif kind == "auth":
        field, pattern = "token", r"[A-Za-z0-9_-]{43}"
    else:
        raise ValueError
    if data.keys() != {field} or not isinstance(data[field], str):
        raise ValueError
    if not re.fullmatch(pattern, data[field]):
        raise ValueError
    return kind, data[field]


def encode(kind, **payload):
    return json.dumps({"v": 1, "type": kind, "payload": payload})

import json
import re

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
    if state.keys() != {"lx", "ly", "rx", "ry", "lt", "rt", "buttons"}:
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
    if not isinstance(raw, str) or len(raw.encode()) > 8192:
        raise ValueError
    msg = json.loads(raw, object_pairs_hook=unique)
    if not isinstance(msg, dict) or not {"v", "type", "payload"} <= msg.keys():
        raise ValueError
    kind, data = msg["type"], msg["payload"]
    if type(msg["v"]) is not int or msg["v"] != 1 or not isinstance(data, dict):
        raise ValueError
    if kind == "gamepad":
        return snapshot(msg)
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

import json
import re


def unique(pairs):
    result = dict(pairs)
    if len(result) != len(pairs):
        raise ValueError
    return result


def parse(raw):
    if not isinstance(raw, str) or len(raw.encode()) > 8192:
        raise ValueError
    msg = json.loads(raw, object_pairs_hook=unique)
    if not isinstance(msg, dict) or msg.keys() != {"v", "type", "payload"}:
        raise ValueError
    kind, data = msg["type"], msg["payload"]
    if type(msg["v"]) is not int or msg["v"] != 1 or not isinstance(data, dict):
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

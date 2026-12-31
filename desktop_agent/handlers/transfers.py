"""One locally approved, memory-bounded transfer on one authenticated socket."""

import asyncio
import base64
import hashlib
import re
import secrets
import time
from dataclasses import dataclass, field
from pathlib import Path, PureWindowsPath

LIMIT = 16 * 1024 * 1024
CHUNK = 5632


def valid_name(name):
    return (
        isinstance(name, str)
        and 0 < len(name) <= 150
        and name == name.strip()
        and not name.endswith(".")
        and name.isprintable()
        and not any(ch in name for ch in r'<>:"/\|?*')
        and not PureWindowsPath(name).is_reserved()
    )


def validate(action, data):
    fields = {
        "poll": set(),
        "offer": {"name", "size", "sha256"},
        "accept": {"id"},
        "push": {"id", "offset", "data"},
        "pull": {"id", "offset"},
        "cancel": {"id"},
        "finish": {"id"},
    }
    if action not in fields or data.keys() != fields[action]:
        raise ValueError
    for key, length in (("id", 32), ("sha256", 64)):
        if key in data and (
            not isinstance(data[key], str)
            or not re.fullmatch(rf"[0-9a-f]{{{length}}}", data[key])
        ):
            raise ValueError
    for key in ("offset", "size"):
        if key in data and (type(data[key]) is not int or not 0 <= data[key] <= LIMIT):
            raise ValueError
    if action == "offer" and not valid_name(data["name"]):
        raise ValueError
    if action == "push":
        block = data["data"]
        if not isinstance(block, str) or not 0 < len(block) <= 7512:
            raise ValueError
        data = dict(data, data=base64.b64decode(block, validate=True))
        if not 0 < len(data["data"]) <= CHUNK:
            raise ValueError
    return action, data


def load_file(path):
    if not valid_name(path.name) or not path.is_file():
        raise ValueError
    with path.open("rb") as source:
        content = source.read(LIMIT + 1)
    if len(content) > LIMIT:
        raise ValueError
    return content


def save_new(path, content, digest):
    if hashlib.sha256(content).hexdigest() != digest:
        raise ValueError
    if not valid_name(path.name):
        raise ValueError
    with path.open("xb") as target:
        try:
            target.write(content)
            target.flush()
        except OSError:
            target.close()
            path.unlink(missing_ok=True)
            raise


@dataclass
class Job:
    owner: object
    device: str
    name: str
    size: int
    sha256: str
    incoming: bool = True
    content: bytes | bytearray = field(default_factory=bytearray)
    id: str = field(default_factory=lambda: secrets.token_hex(16))
    state: str = "offered"
    offset: int = 0
    destination: Path | None = None
    deadline: float = field(default_factory=lambda: time.monotonic() + 180)

    def info(self):
        return {
            "state": self.state,
            "id": self.id,
            "name": self.name,
            "size": self.size,
            "sha256": self.sha256,
            "toPhone": not self.incoming,
        }


class Transfers:
    def __init__(self):
        self.job = None
        self.notice = ""

    def offer(self, ws, device, name, content):
        if self.job or not valid_name(name) or len(content) > LIMIT:
            raise ValueError
        self.job = Job(
            ws,
            device,
            name,
            len(content),
            hashlib.sha256(content).hexdigest(),
            incoming=False,
            content=content,
        )

    def accept(self, job, destination):
        if job is self.job and job.incoming and job.state == "offered":
            job.destination = destination
            job.state = "active"
            job.deadline = time.monotonic() + 180

    def cancel(self, owner):
        if self.job and self.job.owner is owner and self.job.state != "saving":
            self.job = None
            self.notice = "Transfer cancelled"

    def expire(self):
        if self.job and time.monotonic() > self.job.deadline:
            self.cancel(self.job.owner)

    async def handle(self, ws, device, action, data):
        self.expire()
        job = self.job
        if action == "offer":
            if job:
                return {"state": "busy"}
            self.job = Job(ws, device, **data)
            return self.job.info()
        if not job or job.owner is not ws:
            return {"state": "idle"}
        if action == "poll":
            return job.info()
        if data["id"] != job.id:
            return {"state": "cancelled"}
        if action == "cancel":
            self.cancel(ws)
            return {"state": "cancelled"}
        if action == "accept" and not job.incoming and job.state == "offered":
            job.state = "active"
            job.deadline = time.monotonic() + 180
            return job.info()
        if job.state != "active" or data.get("offset", job.offset) != job.offset:
            return {"state": "blocked"}
        job.deadline = time.monotonic() + 180
        if action == "pull" and not job.incoming and job.offset < job.size:
            block = job.content[job.offset : job.offset + CHUNK]
            job.offset += len(block)
            return {"state": "active", "data": base64.b64encode(block).decode("ascii")}
        if action == "push" and job.incoming:
            block = data["data"]
            if job.offset + len(block) <= job.size:
                job.content.extend(block)
                job.offset += len(block)
                return {"state": "active"}
        if action == "finish" and job.offset == job.size:
            job.state = "saving"
            try:
                if job.incoming:
                    await asyncio.to_thread(
                        save_new, job.destination, job.content, job.sha256
                    )
            except (ValueError, OSError):
                self.notice = "Save failed. Choose a new filename."
                return {"state": "failed"}
            finally:
                self.job = None
            self.notice = "Transfer complete"
            return {"state": "done"}
        return {"state": "blocked"}

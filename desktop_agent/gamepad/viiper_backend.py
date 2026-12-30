"""Local VIIPER process and bounded, latest-state-only Xbox stream."""

import hashlib
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

from gamepad.vigem_backend import ViGEmBackend

BUTTONS = {
    "up": 1,
    "down": 2,
    "left": 4,
    "right": 8,
    "start": 16,
    "back": 32,
    "ls": 64,
    "rs": 128,
    "lb": 256,
    "rb": 512,
    "guide": 1024,
    "a": 4096,
    "b": 8192,
    "x": 16384,
    "y": 32768,
}
NEUTRAL = [0] * 7
SERVER_HASH = "f5ef497871cfd6ceee7819964a6759a73eb7c7de2b4ce6ac471974d5b2b96f81"


def report(state):
    return [
        sum(BUTTONS[k] for k in state["buttons"]),
        *(round(state[k] * 255) for k in ("lt", "rt")),
        *(round(state[k] * 32767) for k in ("lx", "ly", "rx", "ry")),
    ]


def configured_backend(folder):
    config = folder / "backend.txt"
    name = (
        config.read_text(encoding="utf-8-sig").strip().lower()
        if config.exists()
        else "vigem"
    )
    if name == "vigem":
        return ViGEmBackend()
    if name != "viiper":
        raise ValueError("Expected vigem or viiper in backend.txt")
    root = (
        folder / "viiper"
        if getattr(sys, "frozen", False)
        else Path(__file__).resolve().parents[1] / "build"
    )
    return ViiperBackend(root)


class ViiperBackend:
    def __init__(self, root, *, attach=True):
        self.root = Path(root).resolve()
        self.attach = attach
        self.model = "xbox360"
        self.server = self.client = self.worker = self.reader = None
        self.pending = None
        self.condition = threading.Condition()
        self.ack = threading.Event()
        self.failed = threading.Event()
        self.rumble = None
        self.temp = None

    def connect(self, rumble=None):
        self.rumble = rumble
        if self.client is not None and not self.failed.is_set():
            return
        self.disconnect()
        self.rumble = rumble
        self.failed.clear()
        self.ack.clear()
        try:
            self._start()
        except (OSError, RuntimeError, subprocess.SubprocessError):
            self.disconnect()
            raise RuntimeError("VIIPER unavailable") from None

    def _start(self):
        exe = self.root / "viiper-windows-amd64.exe"
        node = shutil.which("node.exe")
        if not node or hashlib.sha256(exe.read_bytes()).hexdigest() != SERVER_HASH:
            raise RuntimeError("Missing Node or unverified VIIPER")
        api, usb = (3242, 3241) if self.attach else (33242, 33241)
        self.temp = tempfile.TemporaryDirectory()
        env = {
            k: v
            for k, v in os.environ.items()
            if not k.upper().startswith(("VIIPER_", "NODE_"))
        }
        env.update(APPDATA=self.temp.name, LOCALAPPDATA=self.temp.name)
        usbip = Path(os.environ["ProgramFiles"]) / "USBip"
        if (usbip / "usbip.exe").is_file():
            env["PATH"] = str(usbip) + os.pathsep + os.environ["PATH"]
        opts = {
            "env": env,
            "cwd": self.root,
            "creationflags": subprocess.CREATE_NO_WINDOW,
            "stderr": subprocess.DEVNULL,
        }
        self.server = subprocess.Popen(
            [
                str(exe),
                "server",
                f"--api.addr=127.0.0.1:{api}",
                f"--usb.addr=127.0.0.1:{usb}",
                "--api.require-localhost-auth=true",
                "--usb.report-buffer=0",
                f"--api.auto-attach-local-client={str(self.attach).lower()}",
            ],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            **opts,
        )
        deadline = time.monotonic() + 6
        while True:
            if self.server.poll() is not None or time.monotonic() >= deadline:
                raise RuntimeError("Server unavailable")
            try:
                with socket.create_connection(("127.0.0.1", api), timeout=0.2):
                    break
            except OSError:
                time.sleep(0.05)
        self.client = subprocess.Popen(
            [
                node,
                str(Path(__file__).with_name("viiper_bridge.cjs")),
                str(self.root),
                str(api),
                self.model,
            ],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            **opts,
        )
        self.reader = threading.Thread(target=self._read, daemon=True)
        self.reader.start()
        if not self.ack.wait(8) or self.failed.is_set():
            raise RuntimeError("Device unavailable")
        self.worker = threading.Thread(target=self._write, daemon=True)
        self.worker.start()

    def _fail(self):
        self.failed.set()
        self.ack.set()
        with self.condition:
            self.condition.notify_all()
        if self.server and self.server.poll() is None:
            self.server.kill()

    def _read(self):
        try:
            for line in self.client.stdout:
                parts = line.split()
                if parts in ([b"ready"], [b"sent"]):
                    self.ack.set()
                elif len(parts) == 3 and parts[0] == b"motor" and self.rumble:
                    self.rumble(int(parts[1]), int(parts[2]))
        finally:
            self._fail()

    def _write(self):
        try:
            while True:
                with self.condition:
                    self.condition.wait_for(
                        lambda: self.pending is not None or self.failed.is_set()
                    )
                    if self.failed.is_set():
                        return
                    frame, self.pending = self.pending, None
                self.ack.clear()
                self.client.stdin.write(json.dumps(frame).encode() + b"\n")
                self.client.stdin.flush()
                if not self.ack.wait(0.25):
                    return
        except OSError:
            pass
        finally:
            self._fail()

    def _submit(self, frame):
        with self.condition:
            if self.failed.is_set() or self.client is None:
                raise RuntimeError("VIIPER offline")
            self.pending = frame
            self.condition.notify()

    def set_state(self, state):
        self._submit(report(state))

    def reset(self):
        self._submit(NEUTRAL)

    def disconnect(self):
        self._fail()
        for proc in (self.client, self.server):
            if proc:
                if proc.poll() is None:
                    proc.kill()
                proc.wait()
        for thread in (self.reader, self.worker):
            if thread:
                thread.join()
        if self.client:
            self.client.stdin.close()
            self.client.stdout.close()
        if self.temp:
            self.temp.cleanup()
        self.temp = self.worker = self.reader = self.client = self.server = None
        self.pending = self.rumble = None

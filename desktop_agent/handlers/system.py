import asyncio
import ctypes
import os
import secrets
import subprocess
import time
from pathlib import Path

from services.pc_monitor import snapshot

POWER = ("lock", "sleep", "restart", "shutdown")


def execute(choice):
    if choice == "lock":
        return bool(ctypes.windll.user32.LockWorkStation())
    if choice == "sleep":
        return bool(ctypes.windll.powrprof.SetSuspendState(False, False, False))
    switch = {"restart": "/r", "shutdown": "/s"}[choice]
    # A nonzero timeout implies forced closure on Windows.
    exe = Path(os.environ["SystemRoot"]) / "System32" / "shutdown.exe"
    return (
        subprocess.run(
            [str(exe), switch, "/t", "0"],
            check=False,
            creationflags=subprocess.CREATE_NO_WINDOW,
            capture_output=True,
            timeout=5,
        ).returncode
        == 0
    )


class System:
    """One short-lived confirmation per authenticated connection."""

    def __init__(self):
        self.pending = None
        self.sample = None
        self.sample_time = 0

    async def handle(self, action, payload):
        try:
            if action == "system.status":
                if self.sample is None or time.monotonic() - self.sample_time >= 1:
                    self.sample = await asyncio.to_thread(snapshot)
                    self.sample_time = time.monotonic()
                return self.sample
            if action == "system.prepare":
                token = secrets.token_hex(16)
                self.pending = (payload["choice"], token, time.monotonic() + 30)
                return {"confirmation": token}
            pending, self.pending = self.pending, None
            if (
                action != "system.confirm"
                or pending is None
                or pending[0] != payload["choice"]
                or time.monotonic() >= pending[2]
                or not secrets.compare_digest(pending[1], payload["confirmation"])
            ):
                return None
            ok = await asyncio.to_thread(execute, pending[0])
            return {} if ok else None
        except (OSError, subprocess.TimeoutExpired):
            return None

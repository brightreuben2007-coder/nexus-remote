"""PC-owned catalog. The protocol never accepts executable names or arguments."""

import json
import os
import secrets
import time
from pathlib import Path


def catalog():
    windows = Path(os.environ["SystemRoot"])
    apps = {
        "Calculator": windows / "System32/calc.exe",
        "Notepad": windows / "System32/notepad.exe",
        "Paint": windows / "System32/mspaint.exe",
        "Snipping Tool": windows / "System32/SnippingTool.exe",
        "Character Map": windows / "System32/charmap.exe",
        "File Explorer": windows / "explorer.exe",
    }
    for root in ("ProgramFiles", "ProgramFiles(x86)"):
        if root not in os.environ:
            continue
        for name, relative in {
            "Steam": "Steam/steam.exe",
            "Epic Games": "Epic Games/Launcher/Portal/Binaries/Win64/EpicGamesLauncher.exe",
            "VLC": "VideoLAN/VLC/vlc.exe",
            "Chrome": "Google/Chrome/Application/chrome.exe",
            "Edge": "Microsoft/Edge/Application/msedge.exe",
            "Firefox": "Mozilla Firefox/firefox.exe",
            "OBS Studio": "obs-studio/bin/64bit/obs64.exe",
            "Word": "Microsoft Office/root/Office16/WINWORD.EXE",
            "Excel": "Microsoft Office/root/Office16/EXCEL.EXE",
            "PowerPoint": "Microsoft Office/root/Office16/POWERPNT.EXE",
        }.items():
            path = Path(os.environ[root]) / relative
            if path.is_file():
                apps.setdefault(name, path)
    return {name: path for name, path in sorted(apps.items()) if path.is_file()}


class Launcher:
    def __init__(self, folder):
        self.file = folder / "apps.json"
        self.catalog = catalog()
        self.allowed = {}
        self.last = -1.0
        try:
            saved = json.loads(self.file.read_text(encoding="utf-8"))
            if isinstance(saved, dict):
                self.allowed = {
                    k: v
                    for k, v in saved.items()
                    if isinstance(v, str) and v in self.catalog
                }
        except (OSError, ValueError):
            pass

    def _save(self, values):
        draft = self.file.with_suffix(".tmp")
        draft.write_text(json.dumps(values), encoding="utf-8")
        draft.replace(self.file)
        self.allowed = values

    def add(self, name):
        if name in self.catalog and name not in self.allowed.values():
            self._save({**self.allowed, secrets.token_hex(8): name})

    def remove(self, app_id):
        self._save({k: v for k, v in self.allowed.items() if k != app_id})

    def handle(self, action, data):
        if action == "apps.list":
            return {"apps": [{"id": k, "name": v} for k, v in self.allowed.items()]}
        if action != "apps.open":
            return None
        name = self.allowed.get(data["id"])
        path = self.catalog.get(name)
        now = time.monotonic()
        if not path or not path.is_file() or now - self.last < 1:
            return None
        self.last = now
        try:
            os.startfile(str(path), "open", cwd=str(path.parent))
        except OSError:
            return None
        return {}

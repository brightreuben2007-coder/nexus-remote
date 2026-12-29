"""Per-user installation. Existing device records and backend selection stay in place."""

import os
import shutil
import tempfile
import tkinter as tk
from pathlib import Path
from tkinter import messagebox

from comtypes.client import CreateObject

NAME = "NEXUS Remote"


def install(source, folder, programs):
    folder.mkdir(parents=True, exist_ok=True)
    programs.mkdir(parents=True, exist_ok=True)
    dest = folder / (NAME + ".exe")
    with tempfile.TemporaryDirectory(dir=folder) as temp:
        staged = Path(temp) / dest.name
        shutil.copyfile(source, staged)
        staged.replace(dest)
    shell = CreateObject("WScript.Shell", dynamic=True)
    shortcut = shell.CreateShortcut(str(programs / (NAME + ".lnk")))
    shortcut.TargetPath = str(dest)
    shortcut.WorkingDirectory = str(folder)
    shortcut.IconLocation = str(dest) + ",0"
    shortcut.Save()
    return dest


def main():
    root = tk.Tk()
    root.withdraw()
    folder = Path(os.environ["LOCALAPPDATA"]) / "Programs" / NAME
    programs = Path(os.environ["APPDATA"]) / "Microsoft/Windows/Start Menu/Programs"
    if not messagebox.askokcancel(
        NAME,
        f"Install NEXUS Remote for this Windows account?\n\n{folder}\n\nQuit any running copy from the tray first. Gamepad drivers are installed separately.",
    ):
        return
    try:
        dest = install(Path(__file__).with_name(NAME + ".exe"), folder, programs)
    except (OSError, RuntimeError):
        messagebox.showerror(
            NAME,
            "Could not finish setup. Quit NEXUS in the tray and check write access to your Programs and Start Menu folders.",
        )
        return
    if messagebox.askyesno(NAME, "Installation complete. Open NEXUS Remote now?"):
        os.startfile(dest)


if __name__ == "__main__":
    main()

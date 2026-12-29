"""Tray callbacks queue dashboard work on Tk's owning thread."""

import sys
import winreg
from queue import SimpleQueue
from tkinter import messagebox

import pystray
from PIL import Image

RUN = r"Software\Microsoft\Windows\CurrentVersion\Run"
NAME = "NEXUS Remote"


def enabled(item=None):
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, RUN) as key:
            return winreg.QueryValueEx(key, NAME)[0] == f'"{sys.executable}" --tray'
    except OSError:
        return False


def toggle_startup():
    remove = enabled()
    with winreg.CreateKeyEx(
        winreg.HKEY_CURRENT_USER, RUN, 0, winreg.KEY_SET_VALUE
    ) as key:
        if remove:
            winreg.DeleteValue(key, NAME)
        else:
            winreg.SetValueEx(key, NAME, 0, winreg.REG_SZ, f'"{sys.executable}" --tray')


class Tray:
    def __init__(self, window, icon_path):
        self.window = window
        self.commands = SimpleQueue()
        item = pystray.MenuItem

        def request(name):
            return lambda icon, entry: self.commands.put(name)

        menu = pystray.Menu(
            item("Show dashboard", request("show"), default=True),
            item("Start with Windows", request("startup"), checked=enabled),
            item("Diagnostics", request("diagnostics")),
            pystray.Menu.SEPARATOR,
            item("Quit", request("quit")),
        )
        with Image.open(icon_path) as image:
            self.icon = pystray.Icon("nexus", image.convert("RGBA"), NAME, menu)
        self.icon.run_detached()
        window.root.protocol("WM_DELETE_WINDOW", self.hide)
        self.start_hidden = "--tray" in sys.argv

    def hide(self):
        if self.icon.visible:
            self.window.root.withdraw()
        else:
            self.window.stop()

    def poll(self):
        root = self.window.root
        if self.start_hidden and self.icon.visible:
            self.start_hidden = False
            root.withdraw()
        while not self.commands.empty():
            action = self.commands.get()
            if action == "quit":
                self.window.stop()
            elif action == "startup":
                try:
                    toggle_startup()
                    self.icon.update_menu()
                except OSError:
                    messagebox.showerror(
                        NAME, "Unable to change startup settings.", parent=root
                    )
            else:
                root.deiconify()
                root.lift()
                root.focus_force()
                if action == "diagnostics":
                    self.window.show_diagnostics()

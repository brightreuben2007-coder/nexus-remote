import tempfile
import tkinter as tk
import unittest
from pathlib import Path

from server.authentication import Registry
from server.websocket_server import Agent
from ui.pairing import PairingWindow


class WindowTest(unittest.TestCase):
    def test_qr_lifecycle(self):
        with tempfile.TemporaryDirectory() as directory:
            registry = Registry(Path(directory))
            root = tk.Tk()
            root.withdraw()
            self.addCleanup(root.destroy)
            window = PairingWindow(root, Agent(registry))
            window.online(["192.168.1.2"], 48761, "a" * 64)
            window.tick()
            self.assertGreater(len(window.qr.find_all()), 100)
            _, label = registry.pair(registry.code)
            window.tick()
            self.assertFalse(window.qr.find_all())
            self.assertEqual(window.listbox.get(0), label)
            registry.refresh()
            registry.expires = 0
            window.tick()
            self.assertFalse(window.qr.find_all())
            window.offline("Offline")
            self.assertIsNone(registry.code)

import tempfile
import tkinter as tk
import unittest
from pathlib import Path
from types import SimpleNamespace

from server.authentication import Registry
from server.websocket_server import Agent
from ui.pairing import PairingWindow


class WindowTest(unittest.TestCase):
    def test_dashboard_motion(self):
        with tempfile.TemporaryDirectory() as directory:
            root = tk.Tk()
            root.withdraw()
            self.addCleanup(root.destroy)
            window = PairingWindow(root, Agent(Registry(Path(directory))))
            scene = window.scene
            from unittest.mock import patch

            with (
                patch.object(scene, "winfo_viewable", return_value=True),
                patch.object(scene, "winfo_width", return_value=900),
                patch.object(scene, "winfo_height", return_value=200),
            ):
                scene.layout()
                window.toggle()
                scene.advance(False)
                self.assertEqual(scene.elapsed, 0)
                window.toggle()
                scene.advance(True)
                self.assertEqual(scene.elapsed, 0)
                scene.last = 0
                scene.advance(False)
                self.assertGreater(scene.elapsed, 0)
                self.assertGreater(scene.offset, 0)

    def test_qr_lifecycle(self):
        with tempfile.TemporaryDirectory() as directory:
            registry = Registry(Path(directory))
            root = tk.Tk()
            root.withdraw()
            self.addCleanup(root.destroy)
            window = PairingWindow(root, Agent(registry))
            for width, column in ((940, 1), (380, 0), (1200, 1)):
                window.resize(SimpleNamespace(width=width))
                self.assertEqual(window.info.grid_info()["column"], column)
            window.online(["192.168.1.2"], 48761, "a" * 64)
            window.choose_mode("dark")
            window.agent.accent = "#439AFF"
            window.tick()
            self.assertEqual(window.refresh.cget("bg"), "#439AFF")
            window.show_diagnostics()
            self.assertNotIn("192.168", window.report.cget("text"))
            self.assertNotIn(str(registry.code), window.report.cget("text"))
            self.assertGreater(len(window.qr.find_all()), 100)
            for mode in ("light", "dark", "system"):
                window.choose_mode(mode)
                window.tick()
                self.assertEqual(window.mode_file.read_text(), mode)
                self.assertGreater(len(window.qr.find_all()), 100)
                self.assertNotEqual(
                    window.activity.cget("fg"), window.activity.cget("bg")
                )
            _, label = registry.pair(registry.code)
            window.tick()
            self.assertEqual(len(window.qr.find_all()), 2)
            self.assertEqual(window.listbox.get(0), label)
            registry.refresh()
            registry.expires = 0
            window.tick()
            self.assertEqual(len(window.qr.find_all()), 2)
            window.offline("Offline")
            self.assertIsNone(registry.code)

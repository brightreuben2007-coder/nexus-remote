import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import Mock

from gamepad.controller import Controller
from gamepad.vigem_backend import BUTTONS, ViGEmBackend
from gamepad.viiper_backend import NEUTRAL, ViiperBackend, configured_backend, report

from tests.test_gamepad import STATE


class BackendTests(unittest.TestCase):
    def test_config(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            self.assertIsInstance(configured_backend(root), ViGEmBackend)
            for name, cls in (("viiper", ViiperBackend), ("vigem", ViGEmBackend)):
                (root / "backend.txt").write_text(name)
                self.assertIsInstance(configured_backend(root), cls)
            (root / "backend.txt").write_text("unknown")
            with self.assertRaises(ValueError):
                configured_backend(root)

    def test_model_change_resets_and_reconnects(self):
        backend = ViiperBackend("build")
        backend.connect = Mock()
        backend.disconnect = Mock()
        backend._submit = Mock()
        controller = Controller(backend)
        self.addCleanup(controller.close)
        neutral = dict.fromkeys(STATE, 0)
        neutral["buttons"] = []
        for model in ("dualshock4", "dualsense", "ns2pro"):
            controller.apply("phone", {**neutral, "model": model})
            self.assertEqual(backend.model, model)
            self.assertIsNone(controller.owner)
            backend._submit.assert_called_with(NEUTRAL)
        controller.apply("phone", neutral)
        self.assertEqual(backend.model, "xbox360")
        self.assertEqual(backend.disconnect.call_count, 3)

    def test_mapping(self):
        self.assertEqual(report(STATE), [0x1200, 102, 255, -16384, 32767, 0, -32767])
        self.assertEqual(report({**STATE, "buttons": list(BUTTONS)})[0], 0xF7FF)

    def test_shared_controller_contract(self):
        for backend in (ViGEmBackend(), ViiperBackend("build")):
            with self.subTest(backend=type(backend).__name__):
                backend.connect = Mock()
                backend.disconnect = Mock()
                if isinstance(backend, ViiperBackend):
                    backend._submit = Mock()
                else:
                    backend.pad = Mock()
                    backend.keys = BUTTONS
                backend.reset = Mock(wraps=backend.reset)
                controller = Controller(backend)
                try:
                    controller.apply("phone", STATE)
                    backend.connect.call_args.args[0](128, 32)
                    self.assertEqual(controller.motors, (128, 32))
                    controller.release("phone")
                    self.assertEqual(controller.motors, (0, 0))
                    controller.apply("phone", STATE)
                    time.sleep(0.38)
                    self.assertEqual(backend.reset.call_count, 2)
                    if isinstance(backend, ViiperBackend):
                        backend._submit.assert_called_with(NEUTRAL)
                    else:
                        self.assertEqual(backend.pad.update.call_count, 4)
                finally:
                    controller.close()

    @unittest.skipUnless(
        Path("build/viiper-windows-amd64.exe").exists(), "Run setup_viiper.ps1"
    )
    def test_local_authenticated_stream(self):
        backend = ViiperBackend("build", attach=False)
        self.addCleanup(backend.disconnect)
        backend.connect()
        for action in (lambda: backend.set_state(STATE), backend.reset):
            backend.ack.clear()
            action()
            self.assertTrue(backend.ack.wait(2))
            self.assertFalse(backend.failed.is_set())
        backend.client.kill()
        self.assertTrue(backend.failed.wait(2))
        with self.assertRaises(RuntimeError):
            backend.set_state(STATE)

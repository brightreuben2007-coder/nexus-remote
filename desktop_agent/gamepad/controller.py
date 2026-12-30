import threading
import time

from gamepad.backend import GamepadBackend


class Controller:
    """One active sender. Watchdog runs independently of Windows resize events."""

    def __init__(self, backend: GamepadBackend):
        self.backend = backend
        self.feedback_target = None
        self.motors = (0, 0)
        self.owner = self.deadline = self.worker = None
        self.connected = self.failed = self.closed = False
        self.condition = threading.Condition()

    def _rumble(self, large, small):
        # Native ViGEm callback. Never touch asyncio or Tk on this thread.
        self.motors = (int(large), int(small))

    def apply(self, sender, state):
        with self.condition:
            if self.owner is not None and self.owner is not sender:
                return
            try:
                model = state.get("model", "xbox360")
                if "model" in state:
                    state = state.copy()
                    del state["model"]
                if getattr(self.backend, "model", "xbox360") != model and isinstance(
                    getattr(self.backend, "model", None), str
                ):
                    if self.connected:
                        self.backend.disconnect()
                        self.connected = False
                    self.backend.model = model
                    self.motors = (0, 0)
                if not self.connected:
                    self.backend.connect(self._rumble)
                    self.connected = True
                if self.feedback_target is not sender:
                    self.motors = (0, 0)
                    self.feedback_target = sender
                self.backend.set_state(state)
                self.failed = False
            except (ImportError, RuntimeError, OSError, AssertionError, ValueError):
                self.failed = True
                self._reset()
                raise RuntimeError("Controller unavailable") from None
            held = any(state.values())
            self.owner = sender if held else None
            self.deadline = time.monotonic() + 0.300 if held else None
            if self.worker is None:
                self.worker = threading.Thread(target=self._watch, daemon=True)
                self.worker.start()
            self.condition.notify()

    def _watch(self):
        with self.condition:
            while not self.closed:
                if self.deadline is None:
                    self.condition.wait()
                elif (remaining := self.deadline - time.monotonic()) > 0:
                    self.condition.wait(remaining)
                else:
                    self._reset()

    def _reset(self):
        self.owner = self.deadline = None
        self.motors = (0, 0)
        try:
            self.backend.reset()
        except (RuntimeError, OSError, AssertionError, ValueError):
            self.failed = True
            self.connected = False
            try:
                self.backend.disconnect()
            except (RuntimeError, OSError, AssertionError, ValueError):
                self.failed = True

    def release(self, sender):
        with self.condition:
            if sender is self.feedback_target:
                self.feedback_target = None
                self.motors = (0, 0)
            if sender is self.owner:
                self._reset()
                self.condition.notify()

    def close(self):
        with self.condition:
            self.closed = True
            self.feedback_target = None
            self.condition.notify()
            self.backend.disconnect()
        if self.worker:
            self.worker.join(timeout=1)

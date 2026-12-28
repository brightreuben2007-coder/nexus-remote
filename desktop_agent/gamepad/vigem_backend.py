from gamepad.backend import Rumble

BUTTONS = dict(
    zip(
        [
            "a",
            "b",
            "x",
            "y",
            "lb",
            "rb",
            "ls",
            "rs",
            "back",
            "start",
            "guide",
            "up",
            "down",
            "left",
            "right",
        ],
        [
            "A",
            "B",
            "X",
            "Y",
            "LEFT_SHOULDER",
            "RIGHT_SHOULDER",
            "LEFT_THUMB",
            "RIGHT_THUMB",
            "BACK",
            "START",
            "GUIDE",
            "DPAD_UP",
            "DPAD_DOWN",
            "DPAD_LEFT",
            "DPAD_RIGHT",
        ],
        strict=True,
    )
)


class ViGEmBackend:
    def __init__(self):
        self.pad = None
        self.registered = False

    def connect(self, rumble: Rumble | None = None):
        if self.pad is not None:
            return
        # Lazy import keeps pairing available even without a driver.
        import vgamepad as vg

        self.keys = {
            k: getattr(vg.XUSB_BUTTON, "XUSB_GAMEPAD_" + name)
            for k, name in BUTTONS.items()
        }
        self.pad = vg.VX360Gamepad()
        if rumble is not None:

            def notify(client, target, large, small, led, user):
                rumble(large, small)

            self.pad.register_notification(notify)
            self.registered = True

    def set_state(self, state):
        pad = self.pad
        pad.reset()
        pad.left_joystick_float(state["lx"], state["ly"])
        pad.right_joystick_float(state["rx"], state["ry"])
        pad.left_trigger_float(state["lt"])
        pad.right_trigger_float(state["rt"])
        for key in state["buttons"]:
            pad.press_button(self.keys[key])
        pad.update()

    def reset(self):
        if self.pad is not None:
            self.pad.reset()
            self.pad.update()

    def disconnect(self):
        try:
            self.reset()
            if self.registered:
                self.pad.unregister_notification()
        finally:
            self.registered = False
            self.pad = None

"""Local, interactive Xbox 360 input check for Windows."""

import time


def exercise(pad, button, wait=time.sleep):
    try:
        for x in (1.0, -1.0):
            pad.reset()
            pad.press_button(button=button)
            pad.left_joystick_float(x_value_float=x, y_value_float=0.0)
            pad.update()
            wait(1.5)
            pad.reset()
            pad.update()
            wait(1)
    finally:
        pad.reset()
        pad.update()


if __name__ == "__main__":
    import vgamepad as vg

    controller = vg.VX360Gamepad()
    input(
        "Open joy.cpl > Xbox 360 controller > Properties > Test. "
        "Return here and press Enter to start, then switch back. "
    )
    print("Starting in 5 seconds. Ctrl+C stops the check.")
    try:
        time.sleep(5)
        for _ in range(6):
            exercise(controller, vg.XUSB_BUTTON.XUSB_GAMEPAD_A)
        input("Neutral. Press Enter to disconnect. ")
    except KeyboardInterrupt:
        print("Stopped.")

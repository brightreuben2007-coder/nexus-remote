import unittest
from unittest.mock import Mock, call

from check_gamepad import exercise


class CheckTests(unittest.TestCase):
    def test_directions_and_release(self):
        pad = Mock()
        exercise(pad, 4096, lambda _: None)
        expected = []
        for x in (1.0, -1.0):
            expected.extend(
                [
                    call.reset(),
                    call.press_button(button=4096),
                    call.left_joystick_float(x_value_float=x, y_value_float=0.0),
                    call.update(),
                    call.reset(),
                    call.update(),
                ]
            )
        self.assertEqual(pad.mock_calls, expected + [call.reset(), call.update()])

    def test_interrupt_returns_to_neutral(self):
        pad = Mock()
        with self.assertRaises(KeyboardInterrupt):
            exercise(pad, 4096, Mock(side_effect=KeyboardInterrupt))
        self.assertEqual(pad.mock_calls[-2:], [call.reset(), call.update()])

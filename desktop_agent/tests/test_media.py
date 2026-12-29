import base64
import io
import json
import unittest
from unittest.mock import Mock, patch

from handlers import media
from PIL import Image
from protocol.messages import parse


def frame(action, **payload):
    return json.dumps(
        {
            "v": 1,
            "type": "command",
            "action": "media." + action,
            "request_id": "1",
            "payload": payload,
        }
    )


class MediaTests(unittest.IsolatedAsyncioTestCase):
    def test_schema(self):
        for raw in [
            frame("volume", level=-1),
            frame("volume", level=101),
            frame("volume", level=True),
            frame("volume", level=1.5),
            frame("mute", muted=1),
            frame("previous", extra=2),
            frame("unknown"),
        ]:
            with self.assertRaises(ValueError):
                parse(raw)
        for level in (0, 100):
            self.assertEqual(parse(frame("volume", level=level))[0], "media")

    async def test_media_keys(self):
        with patch.object(media, "inject", return_value=2) as emit:
            for op, key in (("next", 176), ("previous", 177), ("play_pause", 179)):
                self.assertEqual(await media.handle("media." + op, {}), {})
                emit.assert_called_with([(key, 0, 1), (key, 0, 3)])

    async def test_endpoint(self):
        endpoint = Mock()
        endpoint.GetMasterVolumeLevelScalar.return_value = 0.25
        endpoint.GetMute.return_value = 1
        with patch.object(media.AudioUtilities, "GetSpeakers") as device:
            device.return_value.EndpointVolume = endpoint
            result = await media.handle("media.volume", {"level": 25})
            endpoint.SetMasterVolumeLevelScalar.assert_called_once_with(0.25, None)
            self.assertEqual(result, {"volume": 25, "muted": True})
            await media.handle("media.mute", {"muted": False})
            endpoint.SetMute.assert_called_once_with(0, None)

    def test_art_budget(self):
        raw = io.BytesIO()
        Image.effect_noise((480, 480), 80).save(raw, "PNG")
        encoded = media.thumbnail(raw.getvalue())
        self.assertIsNotNone(encoded)
        self.assertLessEqual(len(encoded), 5200)
        with Image.open(io.BytesIO(base64.b64decode(encoded))) as image:
            self.assertLessEqual(image.width, 160)

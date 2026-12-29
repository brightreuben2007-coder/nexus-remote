"""System media keys, default endpoint volume and optional Windows metadata."""

import asyncio
import base64
import io

import comtypes
from comtypes import COMError
from handlers.keyboard import EXTENDED, UP, inject
from PIL import Image
from pycaw.pycaw import AudioUtilities
from winrt.windows.media.control import (
    GlobalSystemMediaTransportControlsSessionManager as Manager,
)
from winrt.windows.media.control import (
    GlobalSystemMediaTransportControlsSessionPlaybackStatus as Playback,
)
from winrt.windows.storage.streams import DataReader

KEYS = {"media.next": 0xB0, "media.previous": 0xB1, "media.play_pause": 0xB3}
ERRORS = (OSError, COMError, RuntimeError, ValueError, AttributeError)


def audio(action, payload):
    comtypes.CoInitialize()
    try:
        endpoint = AudioUtilities.GetSpeakers().EndpointVolume
        if action == "media.volume":
            endpoint.SetMasterVolumeLevelScalar(payload["level"] / 100, None)
        elif action == "media.mute":
            endpoint.SetMute(int(payload["muted"]), None)
        return {
            "volume": round(endpoint.GetMasterVolumeLevelScalar() * 100),
            "muted": bool(endpoint.GetMute()),
        }
    finally:
        comtypes.CoUninitialize()


def thumbnail(data):
    with Image.open(io.BytesIO(data), formats=["JPEG", "PNG", "WEBP", "BMP"]) as image:
        if image.width * image.height > 8_000_000:
            return None
        image.thumbnail((160, 160))
        rgb = image.convert("RGB")
        for size in (160, 104, 64):
            rgb.thumbnail((size, size))
            out = io.BytesIO()
            rgb.save(out, format="JPEG", quality=72)
            if out.tell() <= 3900:
                return base64.b64encode(out.getvalue()).decode("ascii")
    return None


async def cover(reference):
    stream = await reference.open_read_async()
    try:
        size = stream.size
        if not 0 < size <= 4_194_304:
            return None
        reader = DataReader(stream.get_input_stream_at(0))
        try:
            if await reader.load_async(size) != size:
                return None
            data = bytearray(size)
            reader.read_bytes(data)
        finally:
            reader.close()
    finally:
        stream.close()
    return await asyncio.to_thread(thumbnail, data)


async def metadata(result):
    manager = await Manager.request_async()
    current = manager.get_current_session()
    if current is None:
        return
    result["playing"] = current.get_playback_info().playback_status == Playback.PLAYING
    props = await current.try_get_media_properties_async()
    if props is not None:
        result["title"] = (props.title or "")[:110]
        result["artist"] = (props.artist or "")[:80]
        if props.thumbnail:
            result["art"] = await cover(props.thumbnail)


async def handle(action, payload):
    if action in KEYS:
        key = KEYS[action]
        count = inject([(key, 0, EXTENDED), (key, 0, EXTENDED | UP)])
        if count == 1:
            inject([(key, 0, EXTENDED | UP)])
        return {} if count == 2 else None
    try:
        result = await asyncio.to_thread(audio, action, payload)
    except ERRORS:
        if action != "media.status":
            return None
        result = {"volume": None, "muted": None}
    if action == "media.status":
        result.update(playing=None, title="", artist="", art=None)
        try:
            await asyncio.wait_for(metadata(result), 1.5)
        except (*ERRORS, Image.DecompressionBombError, SyntaxError, TypeError):
            pass
    return result

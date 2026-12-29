"""System media keys, default endpoint volume and optional Windows metadata."""

import asyncio
import base64
import io
import time

import comtypes
from comtypes import COMError
from comtypes.client import CreateObject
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


def display_level(service, level=None):
    screens = service.ExecQuery("SELECT * FROM WmiMonitorBrightness WHERE Active=True")
    screen = next(iter(screens), None)
    if screen is None:
        return None

    def prop(obj, name):
        return obj.Properties_.Item(name).Value

    methods = service.ExecQuery(
        "SELECT * FROM WmiMonitorBrightnessMethods WHERE Active=True"
    )
    for target in methods:
        if prop(target, "InstanceName") != prop(screen, "InstanceName"):
            continue
        if level is None:
            return int(prop(screen, "CurrentBrightness"))
        supported = prop(screen, "Level")
        chosen = (
            min(supported, key=lambda step: abs(step - level)) if supported else level
        )
        args = target.Methods_.Item("WmiSetBrightness").InParameters.SpawnInstance_()
        args.Properties_.Item("Timeout").Value = 0
        args.Properties_.Item("Brightness").Value = chosen
        result = target.ExecMethod_("WmiSetBrightness", args)
        if result is not None and prop(result, "ReturnValue") != 0:
            return None
        # Some drivers give no output object, and the reported level can lag.
        for delay in (0, 0.08, 0.16, 0.32):
            if delay:
                time.sleep(delay)
            current = service.ExecQuery(
                "SELECT * FROM WmiMonitorBrightness WHERE Active=True"
            )
            for item in current:
                if (
                    prop(item, "InstanceName") == prop(screen, "InstanceName")
                    and int(prop(item, "CurrentBrightness")) == chosen
                ):
                    return chosen
        return None
    return None


def brightness(level=None):
    comtypes.CoInitialize()
    try:
        service = CreateObject(
            "WbemScripting.SWbemLocator", dynamic=True
        ).ConnectServer(".", r"root\WMI")
        return display_level(service, level)
    except (*ERRORS, NameError, TypeError):
        return None
    finally:
        comtypes.CoUninitialize()


async def handle(action, payload):
    if action == "media.brightness":
        level = await asyncio.to_thread(brightness, payload["level"])
        return {"brightness": level} if level is not None else None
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
        result["brightness"] = await asyncio.to_thread(brightness)
        result.update(playing=None, title="", artist="", art=None)
        try:
            await asyncio.wait_for(metadata(result), 1.5)
        except (*ERRORS, Image.DecompressionBombError, SyntaxError, TypeError):
            pass
    return result

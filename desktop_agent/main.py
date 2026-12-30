import asyncio
import ctypes
import os
import sys
import tkinter as tk
from pathlib import Path

from gamepad.viiper_backend import ViiperBackend, configured_backend
from server.authentication import Registry, identity
from server.network import NetworkProbe
from server.websocket_server import Agent
from ui.pairing import PairingWindow

PORT = 48761


async def monitor(window, agent, tls, pin):
    probe = NetworkProbe()
    try:
        await watch_network(window, agent, tls, pin, probe)
    finally:
        await probe.close()


async def watch_network(window, agent, tls, pin, probe):
    while True:
        addresses = await probe.addresses()
        if not addresses:
            window.offline("Join trusted Private Wi-Fi or connect Tailscale.")
            await asyncio.sleep(4)
            continue
        try:
            async with agent.listen(addresses, PORT, tls):
                window.online(addresses, PORT, pin)
                while True:
                    await asyncio.sleep(4)
                    if await probe.addresses() != addresses:
                        window.offline("Network changed. Checking addresses...")
                        break
        except OSError:
            window.offline("Cannot bind port 48761. Close other agents and retry.")
            await asyncio.sleep(5)


async def main():
    # Use physical coordinates across displays with different scale factors.
    user32 = ctypes.windll.user32
    if not hasattr(
        user32, "SetProcessDpiAwarenessContext"
    ) or not user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4)):
        user32.SetProcessDPIAware()
    activation = None
    if getattr(sys, "frozen", False):
        from ctypes import wintypes

        kernel = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel.CreateEventW.restype = wintypes.HANDLE
        kernel.SetEvent.argtypes = [wintypes.HANDLE]
        kernel.WaitForSingleObject.argtypes = [wintypes.HANDLE, wintypes.DWORD]
        activation = kernel.CreateEventW(
            None, False, False, r"Local\NexusRemoteShowDashboard"
        )
        if activation and ctypes.get_last_error() == 183:
            kernel.SetEvent(activation)
            return
    folder = Path(os.environ["LOCALAPPDATA"]) / "NexusRemote"
    tls, pin = identity(folder)
    backend = configured_backend(folder)
    agent = Agent(Registry(folder), backend)
    base = Path(__file__).resolve().parent
    packaged = getattr(sys, "frozen", False)
    fonts = base / "fonts" if packaged else base.parent / "mobile/assets/fonts"
    for font in fonts.glob("*.ttf"):
        ctypes.windll.gdi32.AddFontResourceExW(str(font), 16, 0)
    root = tk.Tk()
    if packaged:
        root.iconbitmap(str(base / "nexus.ico"))
    window = PairingWindow(root, agent)
    tray = None
    if packaged:
        from ui.tray import Tray

        tray = Tray(window, base / "nexus.ico")
    task = asyncio.create_task(monitor(window, agent, tls, pin))
    try:
        if isinstance(backend, ViiperBackend):
            await asyncio.to_thread(backend.connect, agent.controller._rumble)
        while window.running:
            if task.done():
                task.result()
            if tray:
                if activation and kernel.WaitForSingleObject(activation, 0) == 0:
                    tray.commands.put("show")
                tray.poll()
            window.tick()
            root.update()
            await asyncio.sleep(0.04)
    finally:
        agent.sharing.stop()
        if agent.sharing.closing:
            await asyncio.gather(*agent.sharing.closing, return_exceptions=True)
        if tray:
            tray.icon.stop()
        root.destroy()
        task.cancel()
        await asyncio.gather(task, return_exceptions=True)
        agent.controller.close()


if __name__ == "__main__":
    asyncio.run(main())

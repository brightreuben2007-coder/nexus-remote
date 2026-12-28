import asyncio
import ctypes
import os
import subprocess
import sys
import tkinter as tk
from ipaddress import ip_address, ip_network
from pathlib import Path

from server.authentication import Registry, identity
from server.websocket_server import Agent
from ui.pairing import PairingWindow

PORT = 48761
NETWORKS = [ip_network(n) for n in ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")]


def private_addresses():
    # Fixed local query. No network-supplied text enters PowerShell.
    query = """
    Get-NetConnectionProfile -NetworkCategory Private -ErrorAction SilentlyContinue |
        ForEach-Object {
            Get-NetIPAddress -InterfaceIndex $_.InterfaceIndex -AddressFamily IPv4 |
                Select-Object -ExpandProperty IPAddress
        }
    """
    try:
        result = subprocess.run(
            ["powershell.exe", "-NoProfile", "-NonInteractive", "-Command", query],
            check=True,
            capture_output=True,
            text=True,
            timeout=12,
            creationflags=subprocess.CREATE_NO_WINDOW,
        )
        return sorted(
            {
                addr
                for addr in result.stdout.split()
                if any(ip_address(addr) in net for net in NETWORKS)
            }
        )
    except (OSError, ValueError, subprocess.SubprocessError):
        return []


async def monitor(window, agent, tls, pin):
    while True:
        addresses = await asyncio.to_thread(private_addresses)
        if not addresses:
            window.offline("Join a trusted Private network. Public Wi-Fi is blocked.")
            await asyncio.sleep(4)
            continue
        try:
            async with agent.listen(addresses, PORT, tls):
                window.online(addresses, PORT, pin)
                while True:
                    await asyncio.sleep(4)
                    if await asyncio.to_thread(private_addresses) != addresses:
                        window.offline("Network changed. Checking addresses...")
                        break
        except OSError:
            window.offline("Cannot bind port 48761. Close other agents and retry.")
            await asyncio.sleep(5)


async def main():
    ctypes.windll.user32.SetProcessDPIAware()
    folder = Path(os.environ["LOCALAPPDATA"]) / "NexusRemote"
    tls, pin = identity(folder)
    agent = Agent(Registry(folder))
    base = Path(__file__).resolve().parent
    packaged = getattr(sys, "frozen", False)
    fonts = base / "fonts" if packaged else base.parent / "mobile/assets/fonts"
    for font in fonts.glob("*.ttf"):
        ctypes.windll.gdi32.AddFontResourceExW(str(font), 16, 0)
    root = tk.Tk()
    if packaged:
        root.iconbitmap(str(base / "nexus.ico"))
    window = PairingWindow(root, agent)
    task = asyncio.create_task(monitor(window, agent, tls, pin))
    try:
        while window.running:
            if task.done():
                task.result()
            window.tick()
            root.update()
            await asyncio.sleep(0.04)
    finally:
        root.destroy()
        task.cancel()
        await asyncio.gather(task, return_exceptions=True)
        agent.controller.close()


if __name__ == "__main__":
    asyncio.run(main())

"""Keep the Windows network query warm, never cache its authorization."""

import asyncio
import subprocess
from ipaddress import ip_address, ip_network

NETWORKS = tuple(map(ip_network, ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")))

QUERY = """
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
while ([Console]::ReadLine() -eq 'check') {
    try {
        $ips = Get-NetConnectionProfile | Where-Object NetworkCategory -eq 'Private' |
            ForEach-Object {
                Get-NetIPAddress -InterfaceIndex $_.InterfaceIndex -AddressFamily IPv4 |
                    Select-Object -ExpandProperty IPAddress
            }
        [Console]::WriteLine('OK ' + ($ips -join ' '))
    } catch {
        [Console]::WriteLine('ERROR')
    }
}
"""


class NetworkProbe:
    process = None

    async def _query(self):
        if self.process is None:
            self.process = await asyncio.create_subprocess_exec(
                "powershell.exe",
                "-NoProfile",
                "-NonInteractive",
                "-Command",
                QUERY,
                stdin=asyncio.subprocess.PIPE,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.DEVNULL,
                creationflags=subprocess.CREATE_NO_WINDOW,
            )
        proc = self.process
        proc.stdin.write(b"check\r\n")
        await proc.stdin.drain()
        line = await proc.stdout.readline()
        if not line.startswith(b"OK ") or not line.endswith(b"\n"):
            raise ValueError("Incomplete network check")
        ips = {ip_address(item) for item in line[3:].decode("ascii").split()}
        return sorted(str(ip) for ip in ips if any(ip in net for net in NETWORKS))

    async def addresses(self):
        try:
            # Cold startup occurs before binding any listener. Keep the strict
            # deadline for every check while a connection can be active.
            timeout = 60 if self.process is None else 12
            return await asyncio.wait_for(self._query(), timeout)
        except (OSError, ValueError, subprocess.SubprocessError):
            await self.close()
            return []

    async def close(self):
        proc, self.process = self.process, None
        if proc is not None:
            proc.stdin.close()
            if proc.returncode is None:
                try:
                    proc.kill()
                except ProcessLookupError:
                    pass
            await proc.wait()

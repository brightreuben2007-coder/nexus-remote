"""Keep the Windows network query warm, never cache its authorization."""

import asyncio
import subprocess
from ipaddress import ip_address, ip_network

NETWORKS = tuple(map(ip_network, ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")))

TAIL = ip_network("100.64.0.0/10")


def tailscale(ip):
    return ip in TAIL and str(ip) != "100.100.100.100"


def permitted_pair(local, remote):
    if local.is_loopback:
        return remote.is_loopback
    if tailscale(local):
        return tailscale(remote)
    return all(any(ip in net for net in NETWORKS) for ip in (local, remote))


QUERY = r"""
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
while ([Console]::ReadLine() -eq 'check') {
    try {
        $ips = Get-NetConnectionProfile | Where-Object NetworkCategory -eq 'Private' |
            ForEach-Object {
                Get-NetIPAddress -InterfaceIndex $_.InterfaceIndex -AddressFamily IPv4 |
                    Select-Object -ExpandProperty IPAddress
            }
        $tail = ''
        $cli = Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe'
        if (Test-Path -LiteralPath $cli) {
            try {
                $state = & $cli status --json 2>$null | ConvertFrom-Json
                if ($LASTEXITCODE -eq 0 -and $state.BackendState -eq 'Running') {
                    $active = Get-NetIPAddress -InterfaceAlias Tailscale -AddressFamily IPv4 -AddressState Preferred
                    $match = $active | Where-Object { $_.IPAddress -in $state.TailscaleIPs } | Select-Object -First 1
                    if ($match) {
                        $tail = ' TS=' + $match.IPAddress
                    }
                }
            } catch {
                $tail = ''
            }
        }
        [Console]::WriteLine('OK ' + ($ips -join ' ') + $tail)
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
        raw, _, tail = line[3:].decode("ascii").strip().partition("TS=")
        ips = {ip_address(item) for item in raw.split()}
        lan = sorted(str(ip) for ip in ips if any(ip in net for net in NETWORKS))
        if tail and tailscale(ip_address(tail)):
            return lan[:15] + [tail]
        return lan[:16]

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

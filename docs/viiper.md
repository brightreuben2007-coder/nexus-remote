# Phase 4 evaluation

The approved trial uses [VIIPER v0.10.3](https://github.com/Alia5/VIIPER/releases/tag/v0.10.3). Its effect on phone latency is unknown.

## Windows setup

1. Close games and NEXUS. Create a restore point as the [usbip-win2 project](https://github.com/vadimgrn/usbip-win2) recommends. Keep ViGEm installed for rollback.
2. Use the signed [x64 USBip driver installer](https://github.com/vadimgrn/usbip-win2/releases/tag/v.0.9.8.1). This needs administrator approval and may require a reboot. Keep Windows security protections enabled.
3. Run the server separately without elevating NEXUS. Bind USB/IP to 127.0.0.1:3241 and API to 127.0.0.1:3242, require local API authentication and verify both bindings. Reject conflicts and unknown servers. No new firewall rules. See [server options](https://alia5.github.io/VIIPER/stable/cli/server/).
4. Verify version, device attachment and a single controller in joy.cpl. Select one backend at a time.

## NEXUS configuration

Install Node.js on PATH (tested with 24.19.0). Run desktop_agent/setup_viiper.ps1 from PowerShell for development or add -ForPackagedApp for the installed companion. This stages SHA256-pinned upstream files without installing the driver. Do not run another VIIPER server alongside NEXUS.

With NEXUS closed, put one word in %LOCALAPPDATA%\NexusRemote\backend.txt using UTF-8. Select viiper or vigem. A missing file selects ViGEm. Restart NEXUS after a change. Run the hardware check from desktop_agent with games and the companion closed using .\.venv\Scripts\python.exe -m tests.check_xinput.

## Integration and licensing

The server is GPL-3.0, the published clients are MIT and usbip-win2 lists BSD-2-Clause. Review corresponding source and notice obligations before redistribution. Avoid direct linking to libVIIPER.

The [official clients](https://alia5.github.io/VIIPER/stable/api/overview/) do not list Python. Python sends reports over private process pipes to a Node helper using the MIT client for authentication and [Xbox input and rumble](https://alia5.github.io/VIIPER/stable/devices/xbox360/). The helper uses the server's per-run key. Phone traffic stays on authenticated WSS. The writer retains only the newest unsent state. Client failure stops the owned server.

## Acceptance and rollback

Test both backends with the same axes, triggers, short taps, rumble, timeout and disconnect cases. Check server crash, reconnect, sleep, port conflicts, game compatibility and CPU under load. Compare Wi-Fi timing and 30 minutes of Asphalt on each. To roll back, close the game, neutralize input, stop only the NEXUS-owned server, select ViGEm and restart NEXUS.

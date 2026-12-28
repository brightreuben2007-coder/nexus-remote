# Phase 4 evaluation

Keep the working ViGEm backend selected. Trial [VIIPER v0.10.3](https://github.com/Alia5/VIIPER/releases/tag/v0.10.3) only after approval. Its effect on phone latency is unknown.

## Windows setup if approved

1. Close games and NEXUS. Create a restore point as the [usbip-win2 project](https://github.com/vadimgrn/usbip-win2) recommends. Keep ViGEm installed for rollback.
2. Verify the official [Windows installer](https://alia5.github.io/VIIPER/stable/getting-started/installation/) and its publisher. Leave autostart and immediate launch off. Select USBIP installation. The signed driver needs administrator approval and may require a reboot. Stop if Windows blocks it. Keep Windows security protections enabled.
3. Run the server separately without elevating NEXUS. Bind USB/IP to 127.0.0.1:3241 and API to 127.0.0.1:3242, require local API authentication and verify both bindings. Reject conflicts and unknown servers. No new firewall rules. See [server options](https://alia5.github.io/VIIPER/stable/cli/server/).
4. Verify version, device attachment and a single controller in joy.cpl. Select one backend at a time.

## Integration and licensing

The server is GPL-3.0, the published clients are MIT and usbip-win2 lists BSD-2-Clause. Review corresponding source and notice obligations before redistribution. Avoid direct linking to libVIIPER.

The [official clients](https://alia5.github.io/VIIPER/stable/api/overview/) do not list Python. Prefer a Python socket adapter behind GamepadBackend. A separate helper using a supported MIT client adds another build and communication boundary. Keep phone traffic on authenticated WSS. Handle [Xbox input and rumble](https://alia5.github.io/VIIPER/stable/devices/xbox360/) outside the UI loop. Preserve the neutral watchdog and discard stale input.

## Acceptance and rollback

Test both backends with the same axes, triggers, short taps, rumble, timeout and disconnect cases. Check server crash, reconnect, sleep, port conflicts, game compatibility and CPU under load. Compare Wi-Fi timing and 30 minutes of Asphalt on each. To roll back, close the game, neutralize input, stop only the NEXUS-owned server, select ViGEm and restart NEXUS.

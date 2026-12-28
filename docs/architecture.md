# Architecture

The Flutter client connects over local Wi-Fi to a Python 3.12 agent in the logged-in Windows session. The Tk window and asyncio server share one event loop. Windows network discovery runs off that loop. The agent binds only to RFC 1918 IPv4 addresses on Private profiles and rechecks network membership periodically.

After pairing or authentication, the server accepts ping, validated gamepad snapshots and relative mouse events. A separate mouse handler owns drag state. The first snapshot creates the ViGEm device when selected. With VIIPER selected, the companion starts its private server and authenticated client at startup. See docs/viiper.md. A condition-variable watchdog runs independently of Tk and resets held inputs after 300 ms. The active sender owns the pad until neutral, timeout or disconnection. The controller backend supports an optional rumble callback. The server samples motor levels every 65 ms for the active client. Android renews short vibration pulses and cancels them on pause. The Phase 0 check remains separate.

## Future screen sharing

Keep the router deny-by-default. Check authentication, the registered action and device permissions before dispatch. Pairing alone grants no screen access. The PC user must explicitly enable sharing per device. Show an active sharing indicator with an immediate stop control. Stop capture on backgrounding, disconnection or revocation. Never record, save or log screen content.

Keep capture and encoding off the input handling path. Use a separate process if latency measurements warrant it. See screen-mirroring.md for the Phase 12 checkpoints.

The Windows companion runs a single hidden PowerShell worker to check current Private IPv4 interfaces every four seconds. Each request queries Windows again. Cold startup allows up to 60 seconds before binding. Active checks retain the 12-second deadline. A failed query, worker exit or changed address list closes the listener. The worker exits on stdin EOF and is stopped on companion shutdown.

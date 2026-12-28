# Architecture

The Flutter client connects over local Wi-Fi to a Python 3.12 agent in the logged-in Windows session. The Tk window and asyncio server share one event loop. Windows network discovery runs off that loop. The agent binds only to RFC 1918 IPv4 addresses on Private profiles and rechecks network membership periodically.

The Phase 1 server accepts only pairing, authentication and authenticated ping. The standalone Phase 0 vgamepad check remains isolated from the server.

## Future screen sharing

Keep the router deny-by-default. Check authentication, the registered action and device permissions before dispatch. Pairing alone grants no screen access. The PC user must explicitly enable sharing per device. Show an active sharing indicator with an immediate stop control. Stop capture on backgrounding, disconnection or revocation. Never record, save or log screen content.

Keep capture and encoding off the input handling path. Use a separate process if latency measurements warrant it. See screen-mirroring.md for the Phase 12 checkpoints.

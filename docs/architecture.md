# Architecture

The Android Flutter client will connect over local Wi-Fi to a Python 3.12 agent running in the logged-in Windows session. Phase 0 exercises vgamepad and ViGEmBus directly. No server runs yet.

## Future screen sharing

Keep the router deny-by-default. Check authentication, the registered action and device permissions before dispatch. Pairing alone grants no screen access. The PC user must explicitly enable sharing per device. Show an active sharing indicator with an immediate stop control. Stop capture on backgrounding, disconnection or revocation. Never record, save or log screen content.

Keep capture and encoding off the input handling path. Use a separate process if latency measurements warrant it. See screen-mirroring.md for the Phase 12 checkpoints.

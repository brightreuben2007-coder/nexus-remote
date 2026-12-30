# Phase 12A • View only

1. Pair the phone as usual. On Windows, select the phone under **Paired Devices**. Choose **Allow Screen Sharing** only for a device you trust. Permission starts off, applies to one pairing, and resets on PC app exit.
2. Close sensitive windows. On the S22 choose **SCREEN**. If you need the pairing label, opening SCREEN while permission is off displays it. Return home and retry after approval.
3. The Windows topmost banner identifies the viewer. Use **Stop Sharing** on that banner to stop and remove permission. Closing or minimizing the banner has the same effect. On the phone, **Stop**, **Back** or leaving the foreground ends viewing. Stopping from the phone leaves the PC grant in place.
4. Check that the banner disappears. Verify a new request is refused after revoking PC permission.

The viewer shows the primary display, preserving aspect ratio within 1280 × 720 at up to 30 FPS. Audio, remote touch, monitor selection and quality controls are outside 12A. Protected video can appear black. Lock and UAC desktops may interrupt the image. A system overlay, including the sharing banner, may be visible on the phone.

## Privacy and transport

An authenticated WebSocket advertises viewer support only to clients requesting it. The phone sends screen.start. Windows sends a send-only screen.offer and the phone returns a receive-only screen.answer. ICE host candidates travel inside the descriptions, with no trickle channel, STUN server, TURN server or external signaling service. Encrypted WebRTC media uses negotiated UDP ports. Network policy or VPN routing may block it even when NEXUS controls work. Do not open router ports or disable the firewall.

The offer and answer have a 64 KiB message ceiling. All ordinary traffic retains 8 KiB. A single connection owns the stream. screen.live renews a five-second lease. Lost connections, device revocation, screen.stop and the PC stop control release capture. Android enables secure window mode while viewing. NEXUS has no screen recording or image logging feature.

## Measurements

On 2026-12-30, with the build tools idle, 150 loopback gamepad samples per condition averaged 1.86 ms with streaming off (95th percentile 2.04 ms) and 2.50 ms on (95th percentile 3.34 ms). The generated 720p stream decoded at 28.6 FPS, 0.47 Mbps and 20.4% combined process CPU including the local receiver. First decode took 78 ms. These numbers describe the generated pattern on one PC, not desktop capture or S22 performance.

The phone displays decoded FPS and received video payload Mbps from WebRTC stats, plus PC companion process CPU as a percentage of total logical CPU capacity. FIRST is an estimate in milliseconds from the first capture request to the first renderer callback using the midpoint of a heartbeat round trip. It includes capture startup and assumes symmetric network delay. It is not continuous glass-to-glass latency.

For the synthetic test run `python -m tests.measure_screen` from desktop_agent with the project environment active. It uses a temporary identity, mock controller, generated moving pattern, local encoder and decoder. Pad timing covers sending a snapshot followed by an authenticated ping until pong. It excludes phone networking and physical controller latency. Never send a screenshot of the shared display to report metrics. Use only the numbers.

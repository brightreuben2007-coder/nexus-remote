# Phase 12 · Screen mirroring

Not started. Begin only after Phase 11 is Done or the user explicitly moves this phase earlier. Verify all proposed libraries against current documentation before selecting them.

## 12A · View only

Start with one monitor at 720p and 30 fps. Evaluate Windows Desktop Duplication via dxcam with mss as fallback, aiortc on the PC and flutter_webrtc on Android. Keep only the newest frame. Follow the routing and privacy rules in architecture.md and protocol.md.

Measure capture-to-phone delay, frame rate, CPU usage and bitrate. Compare gamepad latency with sharing off and on. Report the measurements and stop for review. If software encoding is too slow, propose hardware encoding and wait for a decision.

## 12B · Quality and monitors

Add 540p, 720p and 1080p presets, a frame-rate limit, monitor picker, connection quality indicator, pinch zoom and pan.

## 12C · Touch control

Support tap, double tap, long press for right click, drag and scroll. Normalize positions to the video image from 0 to 1. Account for letterboxing and zoom, then map to the correct PC monitor with DPI scaling and desktop offsets. Release held buttons on stream or connection loss.

## Acceptance

Verify smooth viewing on the S22 over local Wi-Fi and Tailscale, accurate taps on every tested monitor and scaling setting, and responsive gamepad input during sharing. UAC and the lock screen may be inaccessible. Protected video may appear black. Audio is excluded.

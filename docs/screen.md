# Phase 12C • Screen controls

1. Pair the phone as usual. Existing and future pairings can open SCREEN and enable CONTROL. Only pair trusted devices. To block one, select it under **Paired Devices** and choose **Disable Screen Sharing**. Blocks survive restarts until explicitly allowed or paired anew.
2. Close sensitive windows. On the S22 choose **SCREEN**. If blocked, opening SCREEN displays the pairing label. Select that device on Windows, choose **Allow Screen Sharing**, then reopen SCREEN.
3. The Windows topmost banner identifies the viewer. Use **Stop Sharing** on that banner to stop and remove permission. Closing or minimizing the banner has the same effect. On the phone, **Stop**, **Back** or leaving the foreground ends viewing. Stopping from the phone leaves the PC grant in place.
4. Check that the banner disappears. Verify a new request is refused after revoking PC permission.

The viewer opens on the primary display at up to 720p and 30 FPS. Pinch around the area you want to see, then drag to pan. Double-tap to enlarge an area to 3× or return to fit. Zoom is capped at 8× and stays on the phone. It does not send pointer events or increase stream bitrate.

Tap the floating magnification badge to expand or collapse the toolbar. **Reset zoom** fits the whole image. **Stream settings** lets you choose 540p, 720p or 1080p, limit playback to 15, 24 or 30 FPS (also 60 FPS at 540p or 720p with Quick Sync) and select an attached display. Press **Apply** to change the stream. Switching displays resets zoom. Reopen SCREEN to refresh the display list after plugging in another monitor. Granting screen sharing permits viewing any attached display. The PC stop control ends viewing across all displays.

The signal icon shows the control connection round-trip time. Three bars mean under 60 ms, two bars mean under 150 ms and one means 150 ms or more. Hold the icon to see the number. Video frame rate and bitrate are shown separately. Resolution presets preserve aspect ratio and never upscale the source. Higher presets can increase bandwidth and CPU usage.

## Control the selected monitor

Every stream opens in **VIEW**. Once the image appears, tap **VIEW** in the bottom bar to switch to **CONTROL**. The current magnification and position stay in place. Tap **CONTROL** again to return to viewing, pan, zoom or change displays.

| In CONTROL | Windows action |
| --- | --- |
| Tap | Left click |
| Double-tap | Double-click |
| Hold for just over half a second without moving | Right click |
| Slide one finger before the long press | Drag with the left button held |
| Slide two fingers vertically | Scroll |

The phone waits 260 ms before dispatching a single tap to distinguish double-taps. Taps starting in the black margins are ignored. Zooming in VIEW before switching to CONTROL can help with small targets. If the display layout changes, stop and reopen SCREEN.

PC playback audio is optional and off at session start. Protected video can appear black. Lock and UAC desktops may interrupt the image. Elevated windows may reject input. A system overlay, including the sharing banner, may be visible on the phone.

## Privacy and transport

An authenticated WebSocket advertises viewer support only to clients requesting it. The phone sends screen.start. Windows sends a send-only screen.offer and the phone returns a receive-only screen.answer. ICE host candidates travel inside the descriptions, with no trickle channel, STUN server, TURN server or external signaling service. Encrypted WebRTC media uses negotiated UDP ports. Network policy or VPN routing may block it even when NEXUS controls work. Do not open router ports or disable the firewall.

The offer and answer have a 64 KiB message ceiling. All ordinary traffic retains 8 KiB. A single connection owns the stream. screen.live renews a five-second lease. Lost connections, device revocation, screen.stop and the PC stop control release capture. Android enables secure window mode while viewing. NEXUS has no screen recording or image logging feature.

## Measurements

Only the authenticated stream owner can request screen.list_monitors, screen.configure or screen.pointer. The server shares dimensions only and validates the requested display index, frame limit and resolution preset. These messages retain the 8 KiB cap. The phone accounts for letterboxing and the current transform before sending normalized coordinates. Windows maps them to physical pixels on the selected display. Leaving control mode, changing display settings and ending the share release a held button. A 300 ms watchdog releases it if drag updates stop.

On 2026-12-30, with the build tools idle, 150 loopback gamepad samples per condition averaged 1.86 ms with streaming off (95th percentile 2.04 ms) and 2.50 ms on (95th percentile 3.34 ms). The generated 720p stream decoded at 28.6 FPS, 0.47 Mbps and 20.4% combined process CPU including the local receiver. First decode took 78 ms. These numbers describe the generated pattern on one PC, not desktop capture or S22 performance.

The phone displays decoded FPS and received video payload Mbps from WebRTC stats, plus PC companion process CPU as a percentage of total logical CPU capacity. FIRST is an estimate in milliseconds from the first capture request to the first renderer callback using the midpoint of a heartbeat round trip. It includes capture startup and assumes symmetric network delay. It is not continuous glass-to-glass latency.

For the synthetic test run `python -m tests.measure_screen` from desktop_agent with the project environment active. It uses a temporary identity, mock controller, generated moving pattern, local encoder and decoder. Pad timing covers sending a snapshot followed by an authenticated ping until pong. It excludes phone networking and physical controller latency. Never send a screenshot of the shared display to report metrics. Use only the numbers.

## Scroll response

Android requests zero playout delay at WebRTC initialization. This prioritizes prompt updates over smoothing packet arrival variation. BUFFER is the interval average in milliseconds spent in the receiver jitter buffer, derived from changes in jitterBufferDelay and jitterBufferEmittedCount. It excludes capture, encoding, network transit, decode and display. FIRST remains the fallback if those counters are unavailable.

Windows borrows BGRA pixels on the capture worker and reuses its scaler. Conversion to an independent YUV frame completes before the next grab. The 720p / 30 FPS default is unchanged. On a congested link try 540p at 30 FPS before reducing the frame limit.

## Phase 13 performance

QSV means that Intel Quick Sync is encoding H.264. CPU means software encoding. The Windows agent prepares the encoder only after an approved viewer requests a stream. Hardware initialization can take several seconds. Without a compatible encoder or H.264 negotiation, aiortc uses its normal software path. A Quick Sync error during a stream triggers software H.264 and caps playback at 30 FPS. No external encoder service or port is used.

For the higher rate, open VIEW, expand the zoom toolbar, choose Stream settings, select 540p or 720p and choose 60 FPS. This is a maximum. The phone, Wi-Fi, monitor refresh and desktop activity can all reduce the delivered rate. Switch to 30 if motion becomes uneven.

Run `python -m tests.measure_screen --60` in desktop_agent to measure a generated moving pattern. Run without the flag for the default. The test waits 1.5 seconds after configuration before sampling. First decode excludes negotiation and hardware initialization. This revision uses the real scaler with generated pixels. Do not treat past results with a different pattern implementation as a direct comparison.

### Phase 13 generated 720p loopback comparison

| Path | FPS limit | Decoded FPS | CPU including receiver | Mbps | Pad off / on mean ms | Pad off / on p95 ms |
|---|---|---|---|---|---|---|
| Software VP8 | 30 | 29.6 | 15.6% | 0.51 | 2.09 / 3.12 | 2.90 / 4.36 |
| Quick Sync | 30 | 25.7 | 10.5% | 0.17 | 2.27 / 3.55 | 2.91 / 5.18 |
| Quick Sync | 60 | 46.0 | 21.6% | 0.28 | 2.33 / 5.15 | 3.04 / 7.33 |

Each condition used 150 authenticated gamepad and ping samples with a mock pad. The 60 FPS setting reached 51.8 FPS in an earlier run. At 30 FPS Quick Sync reduced CPU while delivering fewer frames in this test. Opening or changing an encoder can pause video. Network latency, real desktop capture and S22 decode are excluded. No screen content was collected.

## Phase 14 PC audio

Open SCREEN and wait for the first picture. Tap the speaker beside VIEW or CONTROL to play the PC output on your phone. Tap again to stop sound while leaving video running. The Windows sharing banner shows SCREEN + PC AUDIO while enabled. Stop on either device or leave SCREEN to end both. Audio starts off again when you reopen the viewer.

Any paired viewer with screen access can request audio from the default Windows multimedia playback device. This includes app notifications, voices and other playback. Disable screen sharing for untrusted devices. PC volume is unchanged. No microphone is opened, and no audio file is created. If you change output devices, toggle sound off and on to select the new default. Some protected or exclusive-mode playback may be silent.

For a private test, use the Windows speaker test with the phone volume low. Check sound on the phone, the red PC banner, mute, backgrounding and a fresh session. Do not share recordings. The synthetic benchmark is `python -m tests.measure_screen --audio` from desktop_agent. It substitutes generated pixels and tone blocks for both hardware sources.

On 2026-12-31 the Phase 14 loopback test measured 150 gamepad samples per condition. Mean / p95 times in ms were 2.01 / 3.07 without streaming, 4.34 / 6.38 with video and 4.33 / 6.88 with video and generated audio. The receiver ran on the PC. These measurements exclude phone latency.

# NEXUS Remote Progress

## Current position
Phase: 15
Last completed task: Removed Phase 14 playback from source and implemented paired file transfer. Phase 14 remains installed pending the next update. Universal remote deferred until final build per user request.
Dashboard check: 41 Windows tests and Ruff passed. Preview at 1340 x 830 used about 13% of one core animated and under 1% paused. No in-game benchmark. Globe and falling code pause during gamepad use or when minimized. Molecule removed by request. Windows listener verified after restart.
Next task: Install Phase 15 when requested. Check transfers in both directions, cancellation and SCREEN without audio. Check QSV and 60 FPS on S22, native controller recognition and rumble in games, automatic SCREEN access, zoomed taps, scaling, streaming performance and off-network Tailscale access. Only one physical display was available during development.

## Phases
| Phase | Name | Status |
|---|---|---|
| 0 | Setup and driver check | Done |
| 1 | Secure connection | Done |
| 2 | Gamepad core | Awaiting my test |
| 3 | Gamepad quality | In progress |
| 4 | Production gamepad backend | Done |
| 5 | Touchpad | Done |
| 6 | Keyboard | Done |
| 7 | Media | Awaiting my test |
| 8 | System and monitoring | Awaiting my test |
| 8B | Windows App handoff | Awaiting my test |
| 9 | App launcher | Awaiting my test |
| 10 | Polish and packaging | Awaiting clean-PC and device tests |
| 11 | Remote access | Awaiting off-network test |
| 12 | Screen mirroring | 12C installed, awaiting live device tests |
| 13 | Quick Sync and native controller verification | Installed, connection confirmed |
| 14 | PC playback audio | Removed from source at user request |
| 15 | Paired file transfer | Staged for later installation and live tests |

## Manual tests waiting for me
- [ ] Verify all controls on S22, simultaneous inputs and release on Wi-Fi loss.

## Decisions
- 2026-12-28 Added player-selected Android accent and derived pressed colors to Phase 2. Keep the original orange pair as the default. Exclude pure black and white.
- 2026-12-28 Bring the Windows executable and desktop shortcut forward. Keep the installer and tray integration in Phase 10.
- 2026-12-24 Apply docs/ui-design.md to every screen from Phase 1 onward. The text takes precedence over images.
- 2026-12-24 Schedule screen mirroring after Phase 11 unless explicitly moved earlier. Preserve authenticated routing and per-device permissions.
- 2026-12-24 Reuse the installed ViGEmBus driver. Disabled bundled MSI.

## Known issues and blockers
- ViGEmBus is retired.
- On Windows use the short Flutter SDK path in docs/connection.md to avoid native hook errors.
- Home Wi-Fi approved and set to Private. Agent firewall rule restricted to Private Wi-Fi, local subnet and TCP 48761. Public access remains disabled.

## Session log
- 2026-12-24 Created Android scaffold and Python environment. Neutral controller connected. Two Python tests and one Flutter test passed. Flutter analysis clean. Commit 6aa8617.
- 2026-12-24 Windows XInput confirmed A, both horizontal stick directions and neutral after each release. User approved Phase 0. No visual joy.cpl result claimed.
- 2026-12-24 Received phone references and approval for Windows and inline manual layouts. Implemented secure pairing with Python websockets and Dart HttpClient. Three Flutter tests passed and analysis was clean. Reviewed 100% and 160% previews.
- 2026-12-28 Verified debug APK and eight Python tests. Dart/Python loopback verified pairing, ping, reconnect and rejection of invalid credentials. No S22 connected. Phase 1 checkpoint tagged phase-1-connection.
- 2026-12-28 Added adaptive, monochrome and legacy NEXUS icons. Verified APK icon references, installed on the S22 and confirmed process startup. Phone display and Wi-Fi pairing still need user verification.
- 2026-12-28 Verified the standalone Windows app launched via desktop shortcut and bound the private listener. Retargeted the existing Private Wi-Fi rule. Observed two saved devices and one live connection. Eight Python and three Flutter tests, analysis and Dart interoperability passed.
- 2026-12-28 User confirmed Phase 1 reconnect. Phase 2 adds the multi-touch controller and responsive Windows layout. Windows and S22 builds installed. Twelve Python and nine Flutter tests passed, with clean analysis and Ruff. Live Dart to XInput verified simultaneous sticks, trigger, A and neutral after timeout and disconnect. S22 locked during final check. See docs/gamepad.md. Checkpoint tagged phase-2-gamepad.
- 2026-12-28 Android accent picker installed and launched on the S22. Eleven Flutter tests, twelve Python tests and Flutter analysis passed. Confirm the saved color on the physical phone with the gamepad checks.
- 2026-12-28 Installed the exit update. Twelve Python tests and twelve Flutter tests passed, analysis clean. Dashboard reconnection observed. Phone went to sleep before physical exit check. Continue in order after manual confirmation. Phase 3 editor and settings layouts require review under docs/ui-design.md.
- 2026-12-28 Added three profiles, layout editor, tuning, vibration feedback, latest-state delivery and rolling timing. All 15 Flutter and 13 Python tests passed. Flutter analysis and Ruff clean. Dart loopback test passed, 30 samples averaged 1.97 ms RTT and 0.20 ms jitter. Both builds succeeded. Windows backed up and restarted, S22 updated in place, connection established. Real Wi-Fi timing and gameplay pending. Bundle corrections with phase updates per user request.
- 2026-12-28 User confirmed controller input works in Asphalt. Observed a drop 39 seconds after game launch and three cold network checks exceeding 12 seconds under load. Reused one Windows query process, keeping fresh private network checks. Ruff and 15 Python tests passed. Backed up and updated Windows only. Retest showed an established connection at every sample during more than two minutes with Asphalt running. Phone source port changed between installation and mid-test, then held through the final check. Exact cause and long play stability remain unconfirmed.
- Asphalt stability confirmed by user. Phase 4 evaluation saved in docs/viiper.md. No backend change. A Flutter regression test reproduced stale neutral steering at 76 ms after a redundant 75 ms resend. Scheduling repeats relative to the latest update resolved the test. All 16 Flutter tests passed and analysis was clean. S22 unavailable for live testing. No installation.
- Approved VIIPER and USBip driver installed. Both backends passed live Dart to XInput mapping, watchdog and disconnect checks. 19 Python tests passed. VIIPER selected in local backend.txt. Existing installed companion unchanged pending combined update.
- Phase 5 adds relative mouse motion, clicks, drag, scroll, sensitivity and release watchdog. 22 Windows tests and 18 Flutter tests passed. Ruff and Flutter analysis clean. Authenticated Dart drag preserved 50 combined movements. Local mean RTT 2.45 ms and jitter 0.23 ms. Windows accepted zero-distance SendInput. Packaged companion installed and listening, VIIPER bound to loopback, XInput slot 0 present. Android debug APK built but USB device unavailable. Physical mouse behavior, S22 layouts and game rumble remain unverified.
- 2026-12-28 Combined APK installed in place on the S22. Launch succeeded and the same TCP connection remained established on a second check. VIIPER responsive. Dashboard labels were unavailable through accessibility. Physical gestures remain unverified.
- 2026-12-29 User confirmed TOUCH works. Added approved KEYS layout, Unicode input, shortcuts, one-shot modifiers and input acknowledgments. Light, Dark and System saved independently on each device. 27 Windows tests and 21 Flutter tests passed, Ruff and Flutter analysis clean. Simulated keyboard delivery and authenticated Dart integration passed. Windows and S22 builds installed, connection established. Physical typing, shortcuts and theme checks pending. See docs/keyboard.md.
- 2026-12-29 User confirmed Phase 6. Phase 7 adds playback keys, default endpoint volume and mute, optional metadata and bounded artwork. 32 Windows and 23 Flutter tests passed. Authenticated status read verified, no active player during the check. Commands tested with mocks. Ruff and Flutter analysis clean. Both apps updated in place and S22 reconnected. See docs/media.md.
- Keyboard correction queued for next phase update. Added START (Ctrl+Esc) and WIN+R. NEXT KEY is directly below FUNCTION KEYS, adjacent to the first letter row. All 23 Flutter tests and four Windows keyboard tests passed. Physical shortcut verification pending.
- MEDIA brightness correction queued with the keyboard fixes for the next bundled update. Windows read, same-level write and readback all returned 80%. Verified unsupported and delayed display behavior in tests. All 33 Windows and 23 Flutter tests passed. Physical slider adjustment pending.
- 2026-12-29 Added two-second system monitoring, dashboard meters and one-use confirmation prompts for all four power actions. 37 Windows and 25 Flutter tests passed, lint and analysis clean. Authenticated system data read verified. Power actions mocked only. Both builds installed with prior keyboard and brightness fixes. S22 reconnected. Confirm play, media and display behavior on device. See docs/system.md.
- Phase 8B adds SYSTEM access to Microsoft Windows App and Play Store fallback. No remote shell, credentials, firewall or Windows sign-in changes. 26 Flutter tests and analysis passed. Android update installed. Phone asleep and host address changed. No live Remote Desktop verification. Windows Remote Desktop disabled and client absent at last check.
- Verified the existing NEXUS connection on the new private address. Opened the Microsoft Windows App listing and PC Remote Desktop settings for user review. No sign-in or access settings changed.
- Windows App detected on phone. Remote Desktop enabled and NLA on. User handling sign-in. Phase 9 approved. Added PC-managed list from supported catalog, phone APPS grid and authenticated ID-only launches. 40 Windows and 28 Flutter tests passed. Launch execution mocked. Both builds installed. ADB reported failure but installed SHA256 matched and S22 reconnected. See docs/launcher.md.
- Phase 10. User approved tray and 4.33-second skippable Flutter animation inspired by the clip. Added paired appearance.accent command with capability negotiation, desktop contrast adjustment, opt-in startup, diagnostics and local release signing. See docs/installation.md. Ruff and Flutter analysis clean, 42 Windows and 29 Flutter tests passed. Verified temporary setup staging, shortcut and tray smoke tests, Windows listener, Android release signature and installed debug hash. S22 dozing at initial launch check.
- Phase 10 fix. Accepted the optional boolean accent capability in both ready schemas while rejecting unknown fields. Smoothed intro transitions and replaced large blur effects. 31 Flutter tests and analysis passed. Temporary Dart-to-Python TLS pairing, reconnect, ping and accent passed. Installed matching-signature profile build on S22, verified hash and observed sustained connection. Rebuilt signed release. Physical scan and animation smoothness await user confirmation.
- Android branding. Replaced launcher and splash mark with an orbital N. Zoom blends into the original intro by 420 ms. Duration and skip unchanged. Inspected four Flutter frames, 31 tests passed, verified S22 install and cold launch, observed connection and verified signed release.
- Phase 11. Tailscale installed with approval. Added verified adapter selection, peer separation, optional authenticated route discovery for existing phones and manual pairing support. No firewall changes. 45 Windows and 32 Flutter tests passed, analysis and Ruff clean. Temporary TLS interop, Tailscale ping and S22 TCP connection to the Tailscale listener passed on Wi-Fi. Remote input across separate networks remains unverified.
- Phase 12B. Flutter analysis and Ruff clean, 33 Flutter and 52 Windows tests passed. Verified synthetic pinch, drag, double tap, reset, stream settings access, preset validation and simulated second monitor. Both PC listeners active. S22 dozing after installation. Android distribution release remains at Phase 11.
- Phase 12C. VIEW is the default. Only the active authenticated viewer can enable normalized pointer commands. Cancellation, mode changes, monitor reconfiguration, watchdog, disconnect and stop release drags. 54 Windows and 35 Flutter tests passed, Ruff and Flutter analysis clean. Automated input was mocked. Distribution APK still at Phase 11.
- Phase 12C live check. User confirmed accurate taps and drag release on the S22 in CONTROL. Zoomed input, other display scales, multiple monitors and separate-network Tailscale testing remain unverified.

- Controller picker and automatic SCREEN grants installed on Windows and S22. 55 Windows and 37 Flutter tests passed. Both installed hashes verified. VIIPER accepted DS4, DualSense and Switch 2 Pro reports with USB attachment disabled. Xbox One native initialization failed, so that layout uses Xbox 360 output. Native rumble and actual in-game recognition unverified. Existing and future pairings get SCREEN access until explicitly blocked. Desktop Stop blocks persist across restarts. Distribution APK still at Phase 11.
- Scroll latency update installed on Windows and S22, both hashes verified. User confirmed much smoother scrolling. Borrowed capture pixels, reused fast scaler, enabled Android zero playout delay and added interval BUFFER stats. Synthetic 1080p to 720p VP8 conversion median 10.95 ms before and 2.94 ms after in separate runs. Not a measurement of phone latency. 56 Windows and 37 Flutter tests passed, lint and analysis clean.

- Phase 13 staged, installation deferred at user request. Windows companion and installer verified, S22 profile APK integrity checked, distribution release remains at Phase 11. Verified all three native controller families in Windows with neutral reports and clean removal. Added standard DualShock 4 and DualSense rumble forwarding. 58 Windows tests, 37 Flutter tests and four bridge checks passed. Quick Sync H.264 uses a version-specific aiortc 1.18 sender hook with software fallback. See docs/screen.md for comparable synthetic measurements. Pending live game compatibility, vibration, 60 FPS and scrolling on S22.

- Phase 15. User approved the FILES layout and requested staging only. Windows installer and S22 profile APK staged with SHA-256 checksums in desktop_agent/dist/Phase 15. Verified the packaged transfer modules and removal of screen playback. 64 Windows and 38 Flutter tests passed, including paired WSS transfer in both directions, cancellation, integrity and overwrite protection. Ruff and Flutter analysis clean. Hidden dashboard smoke test passed. See docs/files.md for the 16 MiB limit and manual checks. No live device transfer or installation performed.

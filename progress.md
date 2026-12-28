# NEXUS Remote Progress

## Current position
Phase: 1
Last completed task: Verified the PC listener and S22 are on the same home subnet.
Next task: S22 acceptance on trusted private Wi-Fi. Wait for confirmation before Phase 2.

## Phases
| Phase | Name | Status |
|---|---|---|
| 0 | Setup and driver check | Done |
| 1 | Secure connection | Awaiting my test |
| 2 | Gamepad core | Not started |
| 3 | Gamepad quality | Not started |
| 4 | Production gamepad backend | Not started |
| 5 | Touchpad | Not started |
| 6 | Keyboard | Not started |
| 7 | Media | Not started |
| 8 | System and monitoring | Not started |
| 9 | App launcher | Not started |
| 10 | Polish and packaging | Not started |
| 11 | Remote access | Not started |
| 12 | Screen mirroring | Not started |

## Manual tests waiting for me
- [ ] Run docs/connection.md on the S22, including restart, revocation, manual pairing and large fonts.

## Decisions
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

# Phase 2 · Play over Wi-Fi

Open NEXUS Remote on Windows and the phone. After the phone displays the PC name and latency, tap **PAD**. Open the controller before launching a game so games that enumerate devices at startup can see it. The virtual controller stays available at neutral until the PC app closes or the model changes.

## Controller picker

Tap the controller name in the top status strip. Preview Xbox 360, Xbox One, DualShock 4, DualSense or Switch 2 Pro and tap Apply. The choice is saved with the current profile. Custom button placements override model defaults.

Windows Compatibility is initially on. Games see an Xbox 360 pad and the face buttons follow physical position, so an Xbox A prompt means the bottom button (Cross or Nintendo B). Both Xbox layouts use this output. With VIIPER, turn compatibility off to request a native PlayStation or Switch 2 Pro device. Change models before starting the game. Native DualShock 4 and DualSense forward standard motor intensity to the phone. Nintendo HD rumble, motion sensors, touchpad and adaptive trigger effects remain unavailable.

Windows recognized the three devices individually with neutral input on this laptop. DualShock 4 reported 054C:09CC, DualSense 054C:0CE6 and Switch 2 Pro 057E:2069. A game can require XInput even if Windows detects the controller. For an unresponsive game, exit it, enable Windows Compatibility, apply and relaunch. To check basic mapping without a game, use joy.cpl and verify the four face buttons, stick directions, triggers and release. To repeat the bridge tests run `node desktop_agent/tests/bridge_checks.cjs` from the project root after staging VIIPER. The ViGEm fallback always uses Xbox 360.

## Using the controls

To change the phone colors, expand **ACCENT COLOR** on the dashboard or hold **MENU** for 600 ms and expand **ACCENT COLOR**. Choose a swatch or enter a color such as #48CCAA. Review ACTIVE and PRESSED, then tap **APPLY COLOR**. The choice stays on the phone after restarting. Select orange to restore the original theme. Pure black and white are unavailable. Very dark accents are lightened to remain visible.

- Touch inside either stick well to set your thumb's resting point. Slide in any direction. The orange arc shows direction and the inner ring follows your thumb. The first 13% of travel is a radial dead zone.
- Slide LT or RT downward for analogue pressure. A quick stationary tap gives a full pull for 55 ms. LB and RB are digital bumpers.
- Slide around the D-pad for directions and diagonals. L3 and R3 are separate stick clicks. Use Start and Back directly.
- Hold MENU until the indicator fills (600 ms). Tap EXIT PAD below RESUME to return to the dashboard. A short tap leaves the game running.
- A landscape area of at least 550 × 270 logical pixels is required. Expand split-screen windows to keep targets separate.

## S22 acceptance check

Close games first. With PAD open, run joy.cpl on Windows, choose the virtual Xbox 360 controller and open Properties → Test. Check:

1. Move both sticks to their limits and release. Check all four face buttons, both bumpers, both stick clicks, Start, Back and all D-pad directions.
2. Slide each trigger separately through its range. Windows may display both triggers on a shared axis. Hold a stick, a trigger and A together, then release them separately.
3. Hold input and switch apps. Repeat with a forced app close, then Wi-Fi loss. Check that Windows returns to neutral without a stuck button. Reconnect and confirm new touches work.
4. Rotate in both landscape directions and check reach around the camera cutout. Test the Windows companion in wide and narrow windows.
5. Report controls that are hard to reach and share a gamepad screenshot. Avoid sharing QR codes or pairing credentials.

## Personalize the pad

Hold **MENU** for 600 ms and open **PROFILES & TUNING**. Choose one of three slots. Each remembers its layout, sensitivity, dead zone and vibration level. Open **EDIT LAYOUT**, drag a control and adjust size or opacity. Move or collapse the panel to reach covered controls. Save to keep the changes or cancel to discard them.

The menu shows round-trip time and jitter over up to 30 recent pings. Jitter is the mean absolute difference between consecutive times. These readings exclude touch sampling, game rendering and display delay.

For the Phase 3 check, reopen the pad to verify your profile, then play a single-player game for 30 minutes. Check vibration in a game with controller rumble enabled. Note any stuck inputs and the timing readings. Separately, interrupt Wi-Fi with a stick held and verify it returns to neutral on Windows.

## Developer verification

From desktop_agent, with games closed, run `.\.venv\Scripts\python.exe -m tests.check_xinput` to pair an isolated Dart client over loopback and read the resulting virtual device through XInput. This test uses temporary credentials. It does not test the phone's touchscreen or the Wi-Fi path.

ViGEmBus is retired. This prototype uses the already installed driver and bundles only its client DLL. No driver is installed by opening the app. Do not use virtual controllers where a game's rules prohibit them.

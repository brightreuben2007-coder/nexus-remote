# Windows setup

The existing Nefarius ViGEmBus kernel driver (file version 1.16.112.0 on this PC) is sufficient for the neutral connection check. ViGEmBus is retired. vgamepad 0.2.0 bundles the 1.17.333.0 installer. Keep it disabled as shown. If the driver is missing, stop and review installation separately.

From the repository root in PowerShell, only for a fresh checkout:

```powershell
uv venv --python 3.12 desktop_agent/.venv
$env:VGAMEPAD_SKIP_VIGEMBUS_INSTALL='true'
uv pip install --python desktop_agent/.venv/Scripts/python.exe -r desktop_agent/requirements.txt
cd mobile
flutter pub get
flutter analyze
flutter test
cd ..
```

## Check input

Close games first. Run these commands from the root:

```powershell
desktop_agent\.venv\Scripts\python.exe -m unittest discover -s desktop_agent/tests -t desktop_agent
desktop_agent\.venv\Scripts\python.exe desktop_agent\check_gamepad.py
```

While the script waits, press Win+R and run `joy.cpl`. Select the new Xbox 360 controller, then Properties → Test. Press Enter in the terminal and switch back within five seconds. For 30 seconds button 1 (A) should light with the X axis alternating right and left. Check that each release centers the axis and clears A. Press Enter in the terminal to disconnect.

Anti-cheat software may flag virtual controllers. A standard user agent cannot control elevated windows, UAC prompts or the lock screen.

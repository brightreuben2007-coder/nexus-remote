# Phase 1 · Connect your phone

## Windows

Use a trusted home network. Windows must classify the connection as Private. The agent checks this automatically and stays offline on Public Wi-Fi. Never trust a shared network just to get past this check.

Open **NEXUS Remote** from the Windows desktop. Keep the window open or minimized while using your phone. If the QR expires, click **NEW PAIRING CODE**. For manual pairing, choose **ENTER MANUALLY** on Android and type the values shown on the PC. Previously paired devices can reconnect without a new code. USB is unnecessary for Wi-Fi control.

The standalone executable is installed at `%LOCALAPPDATA%\Programs\NEXUS Remote\NEXUS Remote.exe`. Run only one copy. Close it before starting the Python development version from the repository root.

```powershell
desktop_agent\.venv\Scripts\python.exe desktop_agent\main.py
```

If Windows Firewall blocks the connection, use only a Private-profile inbound TCP rule for port 48761, restricted to the local Wi-Fi subnet and the executable running the agent. Do not enable Public access or router port forwarding. The app does not modify firewall rules.

The agent stores its self-signed identity and device hashes under %LOCALAPPDATA%\NexusRemote. Keep the identity file private. Close the window to stop the server.

## Android

Open the installed NEXUS Remote app. USB debugging is only needed for developer installation and diagnostics. To install a new development build, connect the S22 by USB with debugging authorized. From mobile/ run `flutter run`. If the SDK path contains a space and the native asset hook fails, use its short path. On the development PC the command is:

```powershell
& 'C:\Users\REUBEN~1\flutter\bin\flutter.bat' run
```

Join the same Wi-Fi and allow camera access. Scan only the code on your own PC. A code expires in two minutes, after one successful pairing or after five bad attempts. Select NEW PAIRING CODE for a fresh one. The fallback form needs the private IPv4 address, port, both lines of the fingerprint and the one-time code.

## Device acceptance

1. Pair by QR. Check the PC name, measured round-trip time and matching Android identifier in both apps. Gamepad and other modes remain disabled.
2. Force-close and relaunch the phone app. Confirm it reconnects without scanning. Switch Wi-Fi off and on, then check automatic retry and tap-to-retry.
3. Select that Android identifier on the PC and revoke it. The phone must return to pairing and remain unpaired after restart.
4. Verify rejection of an expired code and a changed fingerprint. Use fresh details to pair manually. Test camera denial.
5. Check pairing and home on the S22 at normal and large font sizes. Share screenshots with codes, QR images and network details covered.

If the PC address changes and retries fail, tap PAIR AGAIN while disconnected and revoke the old entry on the PC. A fingerprint mismatch requires rechecking the identity on the PC before pairing.

## Repeat automated checks

To rebuild the standalone Windows application, first complete the environment setup in setup.md. From the project root run the following commands. The executable is written to `desktop_agent\dist`. The build does not copy pairing data, create shortcuts or replace an installed executable.

```powershell
uv pip install --python desktop_agent/.venv/Scripts/python.exe -r desktop_agent/requirements-build.txt
.\desktop_agent\build_windows.ps1
```

```powershell
cd desktop_agent
.\.venv\Scripts\python.exe -m unittest discover -s tests -v
.\.venv\Scripts\python.exe -m tests.check_dart
cd ../mobile
flutter analyze
flutter test
```

The interoperability test uses temporary loopback credentials delivered to Dart over an anonymous pipe. It does not open a Wi-Fi listener.

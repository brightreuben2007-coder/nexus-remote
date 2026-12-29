# NEXUS Remote 0.1.0

## Windows 10 or 11, x64

1. Use **NEXUS Setup.exe** from a trusted build. If NEXUS is running, right-click its notification icon and choose **Quit** first. Close the dashboard on versions without a tray icon.
2. Confirm the per-user installation and open **NEXUS Remote** from Start. Setup adds a Start menu shortcut. It does not install drivers, enable startup or change firewall settings.
3. On your own trusted private Wi-Fi, allow the companion on private networks if Windows prompts. Keep public access disabled. The companion listens on TCP 48761 when a private network is available.
4. For PAD on a fresh PC, the default backend requires the separately installed [ViGEmBus driver](https://github.com/nefarius/ViGEmBus/releases). This project is retired. Review the source and publisher before approving driver installation. Restart if the driver installer requests it. Skip this step if you only need non-gamepad controls. Existing VIIPER installations retain their selection. The experimental VIIPER runtime and Node are not included.
5. Closing the dashboard keeps the companion running. Double-click the tray icon or reopen NEXUS from Start to show it. Right-click for **Diagnostics**, **Start with Windows** or **Quit**. Startup is optional and initially off. Turning it on starts the companion in the tray at user sign-in.
6. To uninstall, disable startup, quit, then delete the NEXUS Remote shortcut and the NEXUS Remote folder under %LOCALAPPDATA%\Programs. Pairing data stays in %LOCALAPPDATA%\NexusRemote. Revoke phones before removing a PC from use.

The Windows executables are unsigned. Windows or antivirus software may warn about an unfamiliar publisher or simulated input. Verify the source and file hashes. Stop if the file is unexpected or flagged. Do not disable protection.

## Android

Use **app-release.apk** for a new installation. Verify the source before allowing Android to install it, and restore the previous install permission afterward. A development build signed with a different key cannot be upgraded in place with this APK. Removing the development build erases local pairing and preferences.

Open NEXUS. Tap anywhere to skip the intro. On the PC choose **New pairing code**, then scan it on the phone. Keep pairing codes and screenshots containing them private. If the camera is unavailable, use manual pairing with the displayed connection details.

The phone sends its selected accent after connecting and when the preference changes. The most recent connected phone to send a color wins. Windows adapts brightness for contrast, keeps its own Light/Dark/System setting and uses the default orange after restart until a phone syncs.

## Build maintainers

Use desktop_agent/build_windows.ps1 with the project environment and build requirements to create both Windows files in desktop_agent/dist. Run mobile/build_release.ps1 on the signing PC after resolving Flutter dependencies. The release key and Windows-protected password are kept outside the repo in %LOCALAPPDATA%\NexusSigning. Arrange a secure backup of the key and password before distributing. The protected password alone is tied to the Windows user and machine. Never publish or commit signing material.

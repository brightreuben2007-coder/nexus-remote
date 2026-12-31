# NEXUS Remote

Use an Android phone as a game controller, trackpad, keyboard and remote display for a Windows PC. The Flutter app pairs with a Python companion over private Wi-Fi. Once paired, the phone can reconnect without USB.

## What you can do

| Mode | Features |
| --- | --- |
| [Gamepad](docs/gamepad.md) | Custom layouts, analog sticks, triggers and vibration. Choose Xbox compatibility or native PlayStation and Nintendo output through VIIPER. |
| [Screen](docs/screen.md) | View a monitor over WebRTC, zoom and pan, then switch to touch control. Intel Quick Sync can accelerate encoding on supported PCs. |
| [Touch](docs/touchpad.md) and [Keys](docs/keyboard.md) | Move the pointer, scroll, type text and send keyboard shortcuts. |
| [Media](docs/media.md), [System](docs/system.md) and [Apps](docs/launcher.md) | Control playback, check PC performance and launch apps approved on the PC. |
| [Files](docs/files.md) | Send a file in either direction. The recipient approves the transfer and chooses where to save it. |

## How it works

The [Android client](mobile/) sends input over an authenticated WebSocket with TLS certificate pinning. The [Windows companion](desktop_agent/) translates controller snapshots into virtual gamepad reports. A watchdog releases held inputs if updates stop arriving. WebRTC carries video separately from input commands.

**Pair only trusted phones.** Paired devices can request screen access and control the PC. Windows displays a sharing indicator and lets you stop sharing, block screen access or revoke a pairing. File transfers require separate acceptance.

## Run from source

1. Follow the [Windows setup](docs/setup.md) for Python 3.12, Flutter and the Android toolchain. For virtual gamepad support, review the [VIIPER driver setup](docs/viiper.md).
2. From the repository root, start the Windows companion with `desktop_agent\.venv\Scripts\python.exe desktop_agent\main.py`.
3. From `mobile/`, run `flutter run` with an Android device connected for development.
4. Join the same trusted network and [pair the phone](docs/connection.md) with the QR code on Windows.

## Validation and limits

The Phase 15 development build passed 64 Windows tests and 38 Flutter tests. File transfers were tested over a local authenticated connection. Physical phone-to-PC transfer testing is pending. The current limit is one file up to 16 MiB. Native controller support depends on the game.

- [Screen streaming benchmarks and limitations](docs/screen.md)
- [Protocol](docs/protocol.md) and [architecture](docs/architecture.md)
- [Build instructions](docs/installation.md) and [development progress](progress.md)

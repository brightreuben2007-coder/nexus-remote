# SYSTEM

The dashboard shows CPU and RAM usage. Open SYSTEM for the system drive's used percentage, free space and the PC battery level. No battery reported means Windows did not provide a reading. The phone requests a sample every two seconds while connected and viewing either screen. It stops while another page, a confirmation or another app covers the screen.

Every power button opens a confirmation naming the paired PC. Cancel leaves the computer alone. A confirmation expires after 30 seconds and is discarded if the phone loses its connection or goes into the background. Reopen the prompt to try again.

- Lock requires you to unlock the computer locally.
- Sleep interrupts the connection. Wake the computer locally to reconnect.
- Restart and Shut Down can close open apps. Save work first. Windows may block the request or ask you to resolve unsaved work.

If the connection drops before a reply, check the PC before trying again. Windows permissions and power settings may limit these controls.

For a safe check, compare readings with Task Manager and open each power prompt, then tap Cancel. Test actual power transitions only when you are ready for them.

## Remote Desktop

On a paired phone, expand **REMOTE DESKTOP** under **SYSTEM**. Use **GET WINDOWS APP** to open the Microsoft listing on Google Play. Once installed, **OPEN WINDOWS APP** hands off to that client. When connected, NEXUS provides only the current private IPv4 address. If the client does not support the address link or NEXUS is offline, choose a saved PC inside Windows App.

The PC must be awake, reachable and already configured to permit Remote Desktop for your account. Verify the PC identity and sign in through Microsoft. NEXUS pairing does not grant Windows sign-in privileges.

After sign-in, use Start in the remote desktop to open Command Prompt or Windows PowerShell. Use **Run as administrator** and complete the normal Windows authorization prompt for elevated work. The session and its output stay inside Windows App. NEXUS does not accept terminal commands or store Windows credentials.

This handoff does not change Remote Desktop, Windows Firewall, authentication or UAC settings. For account lockouts, use account recovery.

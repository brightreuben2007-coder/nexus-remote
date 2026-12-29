# Remote access with Tailscale

1. Install [Tailscale on Windows](https://tailscale.com/download/windows) and [Tailscale on Android](https://play.google.com/store/apps/details?id=com.tailscale.ipn). Sign in to the same tailnet and connect both clients.
2. Start the Windows companion. Check for **TAILSCALE** in Manual pairing. The current Windows build checks the standard Program Files installation and the Tailscale IPv4 adapter. It needs a running client and a matching address. No public listener, router port forwarding or public firewall exception is needed. Keep the PC awake.
3. On the S22, open NEXUS while still on private Wi-Fi. Wait for Connected. A previously paired phone saves the Tailscale address after authentication. For a new device scan a fresh QR code or enter the Tailscale IP, port, fingerprint and one-time code manually.
4. Keep Tailscale connected on both devices. Disable Wi-Fi on the phone and enable mobile data. Leave the PC on its network. Give NEXUS time to detect the old connection dropping and retry. Open TOUCH and move the pointer to confirm control. Restore Wi-Fi afterward.
5. If it fails, check both clients, the Windows private firewall profile and your tailnet access policy for TCP 48761. Do not disable the firewall. Public network interfaces are excluded from LAN discovery. The phone prefers private LAN and tries the saved Tailscale address next. If the PC is removed from the tailnet and receives a new address, reconnect over private Wi-Fi first.

## Protocol

The upgraded phone includes X-Nexus-Routes with value 1 on the WebSocket handshake. Only after authenticated pairing or token validation can the ready payload include an optional tailscale field. Older clients receive their original reply. The existing TLS fingerprint, token, expiry, revocation and input checks apply on both routes. No new port or unauthenticated control channel is introduced.

Windows checks the [local Tailscale CLI](https://tailscale.com/docs/reference/tailscale-cli) and active adapter together. The [shared address range](https://tailscale.com/docs/concepts/tailscale-ip-addresses) alone does not qualify a Windows interface. The agent rejects connections crossing between the private LAN and Tailscale address ranges. IPv6-only tailnets and custom address pools outside 100.64.0.0/10 are unsupported.

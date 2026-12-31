# Planned protocol

## Phase 1 · Implemented

Use WSS on port 48761 at path /. The QR contains ips (private IPv4 list), port, pin (64 lowercase SHA-256 hex characters over certificate DER) and code (16 random hexadecimal characters). The phone uses an empty trust store and verifies the pin before sending credentials. Browser Origin headers are forbidden.

Each text frame contains exactly v (integer 1), type and payload. The first frame must arrive within eight seconds. Send pair with a code or auth with a token. On success ready returns pc and device, with a fresh 32-byte base64url token only for pair. Android stores it in secure storage. Windows persists only its SHA-256 digest and device label.

After authentication send ping with an empty payload every two seconds. The reply is pong with an empty payload. The phone uses a monotonic stopwatch for round-trip time. Reconnect delays double from one second up to 30 seconds. Denials use close code 4003. Malformed frames and policy violations close the connection. The server accepts up to 240 authenticated messages per second per connection. Binary input, duplicates, extra fields and unrecognized operations are rejected.

## Phase 2 gamepad and future commands

Gamepad frames are enabled after authentication. Each frame adds a nonnegative integer seq below 2^63, strictly increasing on that connection. The payload requires exactly six numeric axes and a list of unique buttons from a, b, x, y, lb, rb, ls, rs, start, back, guide, up, down, left and right. Stale frames cannot refresh the watchdog. No reply is sent for input. A driver failure closes the connection with code 4010. The command and response examples below remain reserved for later phases.

Version 1 uses authenticated WSS with pinned TLS. Reject unknown actions, fields and messages over 8 KB. Commands needing results use request IDs. Input streams receive no response.

```json
{"v":1,"type":"command","action":"media.volume_up","payload":{},"request_id":"1"}
{"v":1,"type":"response","request_id":"1","success":false,"error":{"code":"NOT_ALLOWED","message":"..."}}
{"v":1,"type":"gamepad","seq":1,"payload":{"lx":0,"ly":0,"rx":0,"ry":0,"lt":0,"rt":0,"buttons":["a"]}}
```

Send full snapshots on change at up to 120 Hz, with a held-input refresh every 75 ms. Ignore stale sequence numbers within each connection. Reset to neutral after 300 ms without updates or on disconnect. Sticks range from −1 to 1 with right and up positive. Triggers range from 0 to 1.

## Phase 12 only

Until Phase 12, reject all screen actions and keep the 8 KB limit. Future actions are screen.start, screen.stop, screen.offer, screen.answer, screen.ice, screen.list_monitors and screen.pointer. Require per-device permission and use the existing authenticated WSS connection for signalling. No second unauthenticated port or external signalling, STUN or TURN server.

Only validated screen.offer and screen.answer messages may use up to 64 KB in Phase 12. Keep the 8 KB limit for every other message.

## Controller feedback

After authentication the server may send an unsolicited `rumble` event with integer payload fields `large` and `small` in the range 0 to 255. A pair of zeros stops vibration. Feedback never satisfies a pending ping. Only the current controller client receives motor updates.

The phone replaces pending snapshots with the newest state while writing. The server coalesces pending snapshots and flushes before pong. TCP_NODELAY is enabled on the server.

## Phase 5 mouse stream

Authenticated v1 mouse frames share the increasing gamepad sequence counter. A frame carries exactly v, type, seq and payload. The type is mouse. No acknowledgments are sent.

| Payload op | Additional fields | Effect |
|---|---|---|
| move | dx and dy, integers from -4096 to 4096 | Relative Windows movement |
| scroll | dy, integer from -16 to 16 | Vertical detents, positive upward |
| left or right | None | Single click |
| down | None | Start a left drag |
| hold | None | Refresh an existing drag |
| up | None | Release the left button |

The phone batches motion over 10 ms. Adjacent unsent movement or wheel deltas are summed up to the frame bounds. Button transitions stay ordered. Only the drag owner can move or release during a drag. Release occurs on cancellation, exit, revocation, disconnect or 300 ms without renewed input.

## Phase 6 keyboard

After authentication, keyboard commands use the v1 command envelope above. Each request_id is a strictly increasing positive decimal string of up to 15 digits per connection. Replays and malformed commands close the connection.

- `keyboard.text` carries only `text`, limited to 512 UTF-16 units. Tab and newline become key presses. Other C0 controls are rejected.
- `keyboard.key` carries one allowlisted `key` and a `modifiers` list of unique ctrl, shift, alt or win names. Each batch includes all key releases in reverse order.

The response contains the request ID and a success flag. Failure includes an INPUT_BLOCKED error. Success means Windows accepted the input batch. It cannot confirm that the foreground application rendered the text. Never log text or automatically replay an interrupted command.

## Phase 7 media

Media uses the authenticated command envelope and shares the keyboard request counter. Successful responses include a payload. No playback data is broadcast to inactive clients.

| Action | Request payload | Result |
|---|---|---|
| media.status | Empty | volume, muted, playing, title, artist, art, brightness |
| media.brightness | level, integer from 0 to 100 | Confirmed display brightness, rounded to the nearest supported step |
| media.play_pause, media.previous, media.next | Empty | Empty |
| media.volume | level, an integer from 0 through 100 | volume and muted |
| media.mute | muted, a boolean | volume and muted |

Missing device readings, playback state and artwork may be null. Artwork is an in-memory base64 JPEG of at most 3900 bytes before encoding. The full frame remains subject to the 8192-byte limit. The screen polls every two seconds while active and connected.

## Phase 8 system commands

System actions share the authenticated command request counter. The following fields are accepted in the payload.

| Action | Fields | Response |
|---|---|---|
| system.status | None | CPU, RAM, system drive and battery percentages, RAM capacity, drive name, free GiB and plug status |
| system.prepare | choice | Random confirmation valid for 30 seconds on this connection |
| system.confirm | choice and confirmation | Empty payload if accepted |

The choices are lock, sleep, restart and shutdown. Each preparation replaces any previous confirmation. Each confirmation attempt consumes the pending value. The client never retries a power command automatically.

## Phase 9 app launcher

Authenticated commands use the existing request counter. **apps.list** requires an empty payload. It returns approved names and opaque IDs. **apps.open** requires only an id consisting of 16 lowercase hexadecimal characters. The companion resolves the ID using the current PC approval list, checks the application still exists and accepts at most one launch per second. Paths and command arguments are never accepted. There is no network action for editing the list.

## Controller model

The authenticated gamepad payload may include model equal to dualshock4, dualsense or ns2pro. Omission selects Xbox 360. Each snapshot carries the selection so a reconnect restores it. Only VIIPER switches native output. Pairing now grants SCREEN access by default. The Windows agent persists individual blocks by pairing token digest.

## Screen performance capability

The screen.live and screen.list_monitors responses include an accelerated boolean. Older agents omit it. Only offer 60 FPS when accelerated is true and height is 540 or 720. The agent rejects 1080p at 60 FPS and returns unavailable if acceleration is inactive when the change arrives. The phone allows 11 seconds for screen.start to cover encoder preparation. Other command timeouts are unchanged.

## Files

Clients advertise X-Nexus-Files 1 and require files=true in the authenticated ready payload. File commands use the existing paired WSS connection, increasing request IDs and the 8 KiB JSON limit. No paths, file listeners or directory listing requests are exchanged.

- files.poll returns the current socket's offer or idle. Offers include a random transfer ID, basename, byte count, SHA-256 digest, direction and state. Only one job can be active per companion.
- files.offer proposes a phone upload. The PC chooses a destination locally before files.push is allowed. files.accept allows a download only for a file selected locally on the PC.
- files.push and files.pull use the transfer ID and exact next byte offset. Base64 chunks contain at most 5,632 decoded bytes. Replies acknowledge each chunk.
- files.finish requires all bytes transferred. The receiver verifies size and digest before saving. files.cancel, revocation, disconnect or inactivity discard unfinished work. The final local save may already be committed.

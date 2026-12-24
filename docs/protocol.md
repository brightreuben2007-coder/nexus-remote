# Planned protocol

Version 1 uses authenticated WSS with pinned TLS. Reject unknown actions, fields and messages over 8 KB. Commands needing results use request IDs. Input streams receive no response.

```json
{"v":1,"type":"command","action":"media.volume_up","payload":{},"request_id":"1"}
{"v":1,"type":"response","request_id":"1","success":false,"error":{"code":"NOT_ALLOWED","message":"..."}}
{"v":1,"type":"gamepad","seq":1,"payload":{"lx":0,"ly":0,"rx":0,"ry":0,"lt":0,"rt":0,"buttons":["a"]}}
```

Send full snapshots on change at up to 120 Hz, repeating held inputs every 100 ms. Ignore stale sequence numbers within each connection. Reset to neutral after 300 ms without updates or on disconnect. Sticks range from −1 to 1 with right and up positive. Triggers range from 0 to 1.

## Phase 12 only

Until Phase 12, reject all screen actions and keep the 8 KB limit. Future actions are screen.start, screen.stop, screen.offer, screen.answer, screen.ice, screen.list_monitors and screen.pointer. Require per-device permission and use the existing authenticated WSS connection for signalling. No second unauthenticated port or external signalling, STUN or TURN server.

Only validated screen.offer and screen.answer messages may use up to 64 KB in Phase 12. Keep the 8 KB limit for every other message.

import 'dart:async';

import 'package:flutter/material.dart';

typedef PointerCommand = void Function(
  String operation,
  Offset? point,
  int wheel,
);

/// Invert the centered video transform. Only an existing drag may leave the image.
Offset? videoPoint(Offset local, Rect image, {bool clamp = false}) {
  if (image.isEmpty || (!clamp && !image.contains(local))) return null;
  return Offset(
    ((local.dx - image.left) / image.width).clamp(0.0, 1.0),
    ((local.dy - image.top) / image.height).clamp(0.0, 1.0),
  );
}

class DesktopGestures extends StatefulWidget {
  const DesktopGestures({super.key, required this.image, required this.send});
  final Rect image;
  final PointerCommand send;

  @override
  State<DesktopGestures> createState() => _DesktopGesturesState();
}

class _DesktopGesturesState extends State<DesktopGestures> {
  final fingers = <int, Offset>{};
  Timer? longPress, pendingTap, ticker;
  Offset? origin, point, lastTap, tapPosition, pendingMove;
  bool drag = false, multi = false, consumed = false;
  double wheel = 0;
  int ticks = 0;

  void send(String op, Offset? p, [int dy = 0]) => widget.send(op, p, dy);

  void flushTap() {
    pendingTap?.cancel();
    if (lastTap != null) send('left', lastTap);
    lastTap = null;
  }

  void down(PointerDownEvent event) {
    final local = event.localPosition;
    fingers[event.pointer] = local;
    if (fingers.length > 1) {
      longPress?.cancel();
      ticker?.cancel();
      if (drag) send('cancel', null);
      drag = false;
      multi = true;
      return;
    }
    consumed = false;
    multi = false;
    wheel = 0;
    origin = local;
    point = videoPoint(local, widget.image);
    if (point == null) {
      consumed = true;
      return;
    }
    longPress = Timer(const Duration(milliseconds: 520), () {
      consumed = true;
      send('right', point);
    });
  }

  void move(PointerMoveEvent event) {
    if (!fingers.containsKey(event.pointer)) return;
    fingers[event.pointer] = event.localPosition;
    if (consumed) return;
    if (multi) {
      if (fingers.length != 2) return;
      wheel += event.localDelta.dy / 2;
      final steps = (wheel / 32).truncate().clamp(-16, 16);
      if (steps != 0) {
        wheel -= steps * 32;
        send('scroll', point, steps);
      }
      return;
    }
    if (!drag) {
      if ((event.localPosition - origin!).distance < 9) return;
      longPress?.cancel();
      flushTap();
      drag = true;
      send('down', point);
      ticks = 0;
      ticker = Timer.periodic(const Duration(milliseconds: 20), (_) {
        if (pendingMove != null) {
          send('move', pendingMove);
          pendingMove = null;
          ticks = 0;
        } else if (++ticks >= 5) {
          send('hold', null);
          ticks = 0;
        }
      });
    }
    pendingMove = videoPoint(event.localPosition, widget.image, clamp: true);
  }

  void up(PointerUpEvent event) {
    if (fingers.remove(event.pointer) == null) return;
    longPress?.cancel();
    if (multi || consumed) return;
    if (drag) {
      ticker?.cancel();
      drag = false;
      pendingMove = null;
      send('up', videoPoint(event.localPosition, widget.image, clamp: true));
    } else if (lastTap != null && (origin! - tapPosition!).distance < 30) {
      pendingTap?.cancel();
      send('double', lastTap);
      lastTap = null;
    } else {
      flushTap();
      lastTap = point;
      tapPosition = origin;
      pendingTap = Timer(const Duration(milliseconds: 260), flushTap);
    }
  }

  void clear() {
    longPress?.cancel();
    pendingTap?.cancel();
    ticker?.cancel();
    fingers.clear();
    pendingMove = null;
    lastTap = null;
    if (drag) send('cancel', null);
    drag = false;
  }

  @override
  void didUpdateWidget(DesktopGestures oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.image != oldWidget.image) clear();
  }

  @override
  void dispose() {
    clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: down,
    onPointerMove: move,
    onPointerUp: up,
    onPointerCancel: (_) => clear(),
  );
}

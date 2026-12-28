import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../../core/theme/panel.dart';
import '../connection/dashboard.dart';
import '../connection/session.dart';

class Touchpad extends StatefulWidget {
  const Touchpad(this.session, {super.key});
  final Session session;

  @override
  State<Touchpad> createState() => _TouchpadState();
}

class _TouchpadState extends State<Touchpad> with WidgetsBindingObserver {
  final fingers = <int, Offset>{};
  Timer? hold, repeat, batch;
  Offset motion = Offset.zero;
  double wheel = 0, sensitivity = 1.5;
  bool dragging = false, scrolling = false, tap = false, paused = false;
  Offset origin = Offset.zero;
  bool get online => widget.session.phase == Phase.connected && !paused;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.session.addListener(refresh);
  }

  void refresh() {
    if (!online) clear();
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    paused = state != AppLifecycleState.resumed;
    refresh();
  }

  void event(String op) => widget.session.sendMouse({'op': op});

  void flush() {
    batch?.cancel();
    batch = null;
    if (!online) return;
    final dx = motion.dx.truncate().clamp(-4096, 4096);
    final dy = motion.dy.truncate().clamp(-4096, 4096);
    motion -= Offset(dx.toDouble(), dy.toDouble());
    if (dx != 0 || dy != 0) {
      widget.session.sendMouse({'op': 'move', 'dx': dx, 'dy': dy});
    }
    final steps = wheel.truncate().clamp(-16, 16);
    wheel -= steps;
    if (steps != 0) widget.session.sendMouse({'op': 'scroll', 'dy': steps});
  }

  void clear() {
    hold?.cancel();
    repeat?.cancel();
    batch?.cancel();
    batch = null;
    if (dragging) event('up');
    fingers.clear();
    dragging = scrolling = tap = false;
    motion = Offset.zero;
    wheel = 0;
  }

  void down(PointerDownEvent e) {
    if (!online) return;
    if (fingers.isEmpty) {
      origin = e.localPosition;
      tap = true;
      hold = Timer(const Duration(milliseconds: 380), () {
        if (!online || !tap) return;
        setState(() {
          dragging = true;
          tap = false;
        });
        event('down');
        HapticFeedback.mediumImpact();
        repeat = Timer.periodic(
          const Duration(milliseconds: 90),
          (_) => event('hold'),
        );
      });
    } else {
      flush();
      hold?.cancel();
      repeat?.cancel();
      if (dragging) event('up');
      dragging = tap = false;
      scrolling = true;
      motion = Offset.zero;
    }
    setState(() => fingers[e.pointer] = e.localPosition);
  }

  void move(PointerMoveEvent e) {
    final previous = fingers[e.pointer];
    if (previous == null || !online) return;
    setState(() => fingers[e.pointer] = e.localPosition);
    if (scrolling) {
      if (fingers.length != 2) return;
      wheel -= (e.localPosition.dy - previous.dy) / 80;
    } else {
      if (tap && (e.localPosition - origin).distance < 4) return;
      final delta = e.localPosition - (tap ? origin : previous);
      tap = false;
      hold?.cancel();
      motion += delta * sensitivity;
    }
    batch ??= Timer(const Duration(milliseconds: 10), flush);
  }

  void up(PointerUpEvent e) {
    if (fingers.remove(e.pointer) == null) return;
    flush();
    if (tap && online) event('left');
    if (fingers.isEmpty) clear();
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.session.removeListener(refresh);
    clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hint = !online
        ? 'DISCONNECTED'
        : dragging
        ? 'DRAG'
        : scrolling
        ? 'SCROLL'
        : 'TOUCH';
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, bounds) {
            final large = MediaQuery.textScalerOf(context).scale(14) > 18;
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Expanded(child: Divider(color: outline)),
                          Flexible(
                            flex: 4,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: Text(
                                  'NEXUS',
                                  style: label(32).copyWith(letterSpacing: 3),
                                ),
                              ),
                            ),
                          ),
                          const Expanded(child: Divider(color: outline)),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 82,
                            child: KeyFace(
                              action: () => Navigator.pop(context),
                              child: FittedBox(
                                child: Text('HOME', style: label(16)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Status(widget.session),
                      const SizedBox(height: 16),
                      RawGestureDetector(
                        gestures: {
                          EagerGestureRecognizer:
                              GestureRecognizerFactoryWithHandlers<
                                EagerGestureRecognizer
                              >(EagerGestureRecognizer.new, (_) {}),
                        },
                        child: Listener(
                          key: const Key('touch-surface'),
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: down,
                          onPointerMove: move,
                          onPointerUp: up,
                          onPointerCancel: (_) => setState(clear),
                          child: Container(
                            height: math.max(
                              230.0,
                              bounds.maxHeight - (large ? 400 : 306),
                            ),
                            width: double.infinity,
                            decoration: frame(
                              fingers.isEmpty ? outline : accent,
                            ).copyWith(color: well),
                            child: ClipRRect(
                              borderRadius: radius,
                              child: CustomPaint(
                                painter: _Grid(fingers.values.toList(), accent),
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        scrolling
                                            ? Icons.unfold_more
                                            : Icons.touch_app_outlined,
                                        color: fingers.isEmpty ? muted : accent,
                                        size: 36,
                                      ),
                                      Text(hint, style: label(26)),
                                      if (online && fingers.isEmpty)
                                        const Text(
                                          'Tap to click · Hold to drag\nTwo fingers to scroll',
                                          textAlign: TextAlign.center,
                                          style: body,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          for (final side in ['left', 'right'])
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                child: KeyFace(
                                  primary: true,
                                  action: online ? () => event(side) : null,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                    child: Text(
                                      side.toUpperCase(),
                                      style: label(20),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text('SENSITIVITY', style: label(16)),
                          ),
                          Text(
                            '${sensitivity.toStringAsFixed(1)}×',
                            style: readout.copyWith(color: accent),
                          ),
                        ],
                      ),
                      Slider(
                        min: 0.5,
                        max: 3,
                        divisions: 25,
                        value: sensitivity,
                        activeColor: accent,
                        onChanged: (value) =>
                            setState(() => sensitivity = value),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Grid extends CustomPainter {
  _Grid(this.points, this.color);
  final List<Offset> points;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final dot = Paint()..color = outline.withAlpha(115);
    for (double x = 12; x < size.width; x += 18) {
      for (double y = 12; y < size.height; y += 18) {
        canvas.drawCircle(Offset(x, y), 0.9, dot);
      }
    }
    for (final p in points) {
      canvas.drawCircle(p, 30, Paint()..color = color.withAlpha(42));
      canvas.drawCircle(
        p,
        30,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_Grid old) => true;
}

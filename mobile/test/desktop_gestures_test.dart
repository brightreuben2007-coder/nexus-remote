import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_remote/features/screen/desktop_gestures.dart';
import 'package:nexus_remote/features/screen/zoom_surface.dart';

void main() {
  test('Inverts a translated zoom and ignores letterboxes', () {
    const image = Rect.fromLTWH(-200, -100, 1200, 800);
    expect(videoPoint(const Offset(100, 300), image), const Offset(.25, .5));
    expect(videoPoint(const Offset(1001, 300), image), isNull);
    expect(
      videoPoint(const Offset(1001, 300), image, clamp: true),
      const Offset(1, .5),
    );
  });
  testWidgets('Control recognizes clicks, holds, drag, cancel and scroll', (
    tester,
  ) async {
    final ops = <String>[];
    final points = <Offset?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ZoomSurface(
            aspect: 16 / 9,
            pointer: (op, p, dy) {
              ops.add(op);
              points.add(p);
            },
            child: const ColoredBox(color: Colors.black),
          ),
        ),
      ),
    );
    const center = Offset(400, 300);
    const wait = Duration(milliseconds: 300);
    await tester.tapAt(const Offset(300, 40));
    await tester.pump(wait);
    expect(ops, isEmpty);
    await tester.tapAt(center);
    await tester.pump(wait);
    expect(points.single, const Offset(.5, .5));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(center);
    await tester.longPressAt(center);
    expect(ops, ['left', 'double', 'right']);
    ops.clear();
    final drag = await tester.startGesture(center);
    await drag.moveBy(const Offset(60, 0));
    await tester.pump(const Duration(milliseconds: 140));
    await drag.cancel();
    expect(ops, ['down', 'move', 'hold', 'cancel']);
    ops.clear();
    final a = await tester.startGesture(center);
    final b = await tester.startGesture(const Offset(460, 300));
    await a.moveBy(const Offset(0, 40));
    await b.moveBy(const Offset(0, 40));
    await b.up();
    await a.up();
    expect(ops, ['scroll']);
    ops.clear();
    final edge = await tester.startGesture(center);
    await edge.moveTo(const Offset(200, 12));
    await edge.up();
    expect(ops, ['down', 'up']);
    expect(points.last!.dy, 0);
    await tester.pump(wait);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_remote/features/connection/session.dart';
import 'package:nexus_remote/features/touchpad/touchpad.dart';

class PointerSession extends Session {
  final events = <Map<String, dynamic>>[];
  PointerSession() {
    phase = Phase.connected;
    pc = 'RUBEN-PC';
    latency = 7;
  }
  @override
  bool get paired => true;
  @override
  void sendMouse(Map<String, dynamic> event) => events.add(event);
}

void main() {
  for (final scale in [1.0, 1.6]) {
    testWidgets('Touch gestures, cancellation and controls at $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final session = PointerSession();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Touchpad(session),
          ),
        ),
      );
      final pad = find.byKey(const Key('touch-surface'));
      final center = tester.getCenter(pad);
      await tester.tap(pad);
      expect(session.events.single['op'], 'left');
      final one = await tester.startGesture(center);
      await one.moveBy(const Offset(10, 6));
      await one.moveBy(const Offset(6, 2));
      await tester.pump(const Duration(milliseconds: 12));
      expect(session.events.last, {'op': 'move', 'dx': 24, 'dy': 12});
      await one.up();
      final a = await tester.startGesture(center, pointer: 21);
      final b = await tester.startGesture(
        center + const Offset(50, 0),
        pointer: 22,
      );
      await a.moveBy(const Offset(0, -40));
      await b.moveBy(const Offset(0, -40));
      await a.up();
      await b.up();
      expect(session.events.last, {'op': 'scroll', 'dy': 1});
      final drag = await tester.startGesture(center);
      await tester.pump(const Duration(milliseconds: 390));
      expect(session.events.last['op'], 'down');
      await drag.moveBy(const Offset(8, 0));
      await tester.pump(const Duration(milliseconds: 95));
      expect(session.events.last['op'], 'hold');
      await drag.cancel();
      expect(session.events.last['op'], 'up');
      await tester.ensureVisible(find.text('RIGHT'));
      await tester.tap(find.text('RIGHT'));
      expect(session.events.last['op'], 'right');
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  }
}

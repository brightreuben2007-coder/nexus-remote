import 'package:flutter/material.dart';
import 'package:nexus_remote/features/connection/session.dart';
import 'package:nexus_remote/features/gamepad/picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_remote/features/gamepad/profiles.dart';
import 'package:nexus_remote/features/gamepad/controls.dart';

void main() {
  testWidgets('Compact picker previews and switches Windows output', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(550, 270);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = Session();
    addTearDown(session.dispose);
    final pad = PadProfile();
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: PadPicker(pad, session))),
    );
    await tester.ensureVisible(find.text('DUALSENSE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DUALSENSE'));
    await tester.pumpAndSettle();
    expect(pad.model, PadModel.dualsense);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(pad.compatibility, false);
    expect(tester.takeException(), isNull);
  });
  test('Pad layout, wire model and compatibility persist', () {
    for (final model in PadModel.values) {
      final p = PadProfile()
        ..model = model
        ..compatibility = !model.native;
      final copy = p.copy();
      expect(copy.model, model);
      final controls = Controls()..profile = copy;
      expect(controls.snapshot['model'], model.native ? model.name : null);
      copy.compatibility = true;
      expect(controls.snapshot.containsKey('model'), false);
      final layout = Layout(const Size(780, 360), copy);
      expect(
        layout.zones['leftStick']!.center.dy > layout.zones['dpad']!.center.dy,
        model.sony,
      );
    }
    expect(PadModel.ns2pro.legend('a'), 'B');
    expect(PadModel.dualsense.legend('back'), 'CREATE');
  });
}

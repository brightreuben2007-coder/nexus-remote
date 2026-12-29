import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_remote/features/connection/session.dart';
import 'package:nexus_remote/features/system/system.dart';

class FakePC extends Session {
  FakePC() {
    phase = Phase.connected;
    pc = 'PC';
  }
  int reads = 0;
  final actions = <String>[];
  @override
  Future<Map<String, dynamic>?> system(
    String action, [
    Map<String, dynamic> payload = const {},
  ]) async {
    if (action == 'status') {
      reads++;
      return {
        'cpu': 42,
        'ram': 75,
        'disk': 50,
        'battery': null,
        'drive': 'C:',
        'free_gb': 46,
        'ram_gb': 16,
      };
    }
    actions.add(action);
    return {'confirmation': 'test'};
  }
}

void main() {
  for (final scale in [1.0, 1.6]) {
    testWidgets('Monitor and confirm at $scale', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final pc = FakePC();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: SystemScreen(pc),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('42%'), findsOneWidget);
      expect(find.text('No battery reported'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(pc.reads, 2);
      Future<void> press(String text) async {
        final target = find.text(text).last;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await press('SHUT DOWN');
      final before = pc.reads;
      await tester.pump(const Duration(seconds: 3));
      expect(pc.reads, before);
      await press('CANCEL');
      expect(pc.actions, ['prepare']);
      await press('RESTART');
      await press('RESTART');
      expect(pc.actions, ['prepare', 'prepare', 'confirm']);
      await tester.pumpWidget(const SizedBox());
    });
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_remote/features/connection/session.dart';
import 'package:nexus_remote/features/launcher/apps.dart';

class FakeLauncher extends Session {
  FakeLauncher() {
    phase = Phase.connected;
    pc = 'TEST-PC';
  }
  bool approved = false;
  Map<String, dynamic>? opened;
  @override
  Future<Map<String, dynamic>?> apps(
    String action, [
    Map<String, dynamic> payload = const {},
  ]) async {
    if (action == 'list') {
      return {
        'apps': [
          if (approved) {'id': '0123456789abcdef', 'name': 'Calculator'},
        ],
      };
    }
    opened = payload;
    return {};
  }
}

void main() {
  for (final scale in [1.0, 1.6]) {
    testWidgets('Approved apps only at $scale', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final session = FakeLauncher();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: AppsScreen(session),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('NO APPS ADDED'), findsOneWidget);
      session.approved = true;
      await tester.tap(find.text('REFRESH'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CALCULATOR'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(session.opened, {'id': '0123456789abcdef'});
      session.approved = false;
      await tester.tap(find.text('REFRESH'));
      await tester.pumpAndSettle();
      expect(find.text('CALCULATOR'), findsNothing);
    });
  }
}

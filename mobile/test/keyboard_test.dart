import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:nexus_remote/app.dart';
import 'package:nexus_remote/core/theme/panel.dart';
import 'package:nexus_remote/features/connection/session.dart';
import 'package:nexus_remote/features/keyboard/keys.dart';

class KeySession extends Session {
  KeySession() {
    phase = Phase.connected;
    pc = 'TEST-PC';
    latency = 8;
  }
  bool accepted = true;
  final sent = <Map<String, dynamic>>[];
  @override
  bool get paired => true;
  @override
  Future<bool> keyboard(Map<String, dynamic> payload) async {
    sent.add(payload);
    return accepted;
  }
}

void main() {
  for (final scale in [1.0, 1.6]) {
    testWidgets('Text delivery and single-use modifiers at $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final session = KeySession();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: KeysScreen(session),
          ),
        ),
      );
      Future<void> press(String name) async {
        final target = find.text(name).first;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tester.enterText(find.byType(TextField), 'é😀');
      session.accepted = false;
      await press('SEND TEXT');
      expect(find.text('é😀'), findsOneWidget);
      session.accepted = true;
      await press('SEND TEXT');
      expect(session.sent.last, {'text': 'é😀'});
      expect(find.text('é😀'), findsNothing);
      await press('ALT');
      await press('TAB');
      expect(session.sent.last, {
        'key': 'tab',
        'modifiers': ['alt'],
      });
      await press('ENTER');
      expect(session.sent.last['modifiers'], isEmpty);
      await press('START');
      expect(session.sent.last, {
        'key': 'esc',
        'modifiers': ['ctrl'],
      });
      await press('WIN+R');
      expect(session.sent.last, {
        'key': 'r',
        'modifiers': ['win'],
      });
      final win = tester.getCenter(find.text('WIN'));
      expect(
        win.dy,
        greaterThan(tester.getCenter(find.text('FUNCTION KEYS')).dy),
      );
      expect((tester.getCenter(find.text('R')) - win).distance, lessThan(180));
      await press('WIN');
      await press('R');
      expect(session.sent.last, {
        'key': 'r',
        'modifiers': ['win'],
      });
      await press('R');
      expect(session.sent.last['modifiers'], isEmpty);
      await press('COPY');
      expect(session.sent.last, {
        'key': 'c',
        'modifiers': ['ctrl'],
      });
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('Saved appearance and system brightness', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final platform = tester.binding.platformDispatcher;
    addTearDown(platform.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(NexusApp(session: KeySession()));
    for (final mode in [ThemeMode.light, ThemeMode.dark, ThemeMode.system]) {
      final selector = find.byKey(ValueKey(mode));
      await tester.ensureVisible(selector);
      await tester.pumpAndSettle();
      await tester.tap(selector);
      await tester.pumpAndSettle();
      expect(appearance.value, mode);
      expect(await themeStore.read(key: 'appearance'), mode.name);
    }
    for (final level in Brightness.values) {
      platform.platformBrightnessTestValue = level;
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(find.byType(Scaffold))).brightness, level);
    }
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_remote/preloader.dart';

void main() {
  testWidgets('Intro finishes or skips on tap', (tester) async {
    for (final skip in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: LaunchSequence(key: UniqueKey(), child: const Text('HOME')),
        ),
      );
      await tester.pump();
      expect(find.bySemanticsLabel('Skip NEXUS intro'), findsOneWidget);
      if (skip) {
        await tester.tapAt(const Offset(100, 100));
      } else {
        for (int i = 0; i < 22; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      }
      await tester.pump();
      expect(find.bySemanticsLabel('Skip NEXUS intro'), findsNothing);
      expect(find.text('HOME'), findsOneWidget);
    }
  });
}

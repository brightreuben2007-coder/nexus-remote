import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_remote/features/connection/session.dart';
import 'package:nexus_remote/features/media/media.dart';

class Player extends Session {
  Player() {
    phase = Phase.connected;
    pc = 'TEST-PC';
    latency = 5;
  }
  final calls = <String>[];
  bool playing = true;
  int volume = 50;
  int brightness = 40;
  bool muted = false;
  @override
  Future<Map<String, dynamic>?> media(
    String action, [
    Map<String, dynamic> payload = const {},
  ]) async {
    calls.add(action);
    if (action == 'play_pause') playing = !playing;
    if (action == 'volume') volume = payload['level'] as int;
    if (action == 'brightness') brightness = payload['level'] as int;
    if (action == 'mute') muted = payload['muted'] as bool;
    return {
      'volume': volume,
      'brightness': brightness,
      'muted': muted,
      'playing': playing,
      'title': 'A long title for a small display',
      'artist': 'Artist',
      'art': null,
    };
  }
}

void main() {
  for (final scale in [1.0, 1.6]) {
    testWidgets('Media control and pause polling $scale', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final session = Player();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: MediaScreen(session),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('NOW PLAYING'), findsOneWidget);
      for (final icon in [
        Icons.pause_rounded,
        Icons.skip_previous_rounded,
        Icons.skip_next_rounded,
        Icons.volume_up,
      ]) {
        final target = find.byIcon(icon);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }
      expect(
        session.calls,
        containsAllInOrder(['play_pause', 'previous', 'next', 'mute']),
      );
      expect(session.muted, isTrue);
      await tester.drag(find.byType(Slider).first, const Offset(45, 0));
      await tester.pumpAndSettle();
      expect(session.volume, greaterThan(50));
      final slider = find.byKey(const Key('pc-brightness'));
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      await tester.drag(slider, const Offset(45, 0));
      await tester.pumpAndSettle();
      final raised = session.brightness;
      expect(raised, greaterThan(40));
      await tester.drag(slider, const Offset(-45, 0));
      await tester.pumpAndSettle();
      expect(session.brightness, lessThan(raised));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      final count = session.calls.length;
      await tester.pump(const Duration(seconds: 5));
      expect(session.calls.length, count);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox());
    });
  }
}

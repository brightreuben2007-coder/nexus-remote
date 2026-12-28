import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_remote/app.dart';
import 'package:nexus_remote/core/network/link.dart';
import 'package:nexus_remote/features/connection/session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final titles = FontLoader('Barlow')
      ..addFont(rootBundle.load('assets/fonts/BarlowCondensed-Bold.ttf'))
      ..addFont(rootBundle.load('assets/fonts/BarlowCondensed-SemiBold.ttf'));
    final mono = FontLoader('Plex')
      ..addFont(rootBundle.load('assets/fonts/IBMPlexMono-Regular.ttf'));
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    await titles.load();
    await mono.load();
  });
  test('Reject public addresses, missing credentials and extra fields', () {
    for (final value in [
      '8.8.8.8',
      '127.0.0.1',
      '169.254.1.2',
      '192.168.1.2/path',
    ]) {
      expect(Endpoint.local(value), isFalse);
    }
    expect(Endpoint.local('192.168.1.2'), isTrue);
    expect(() => Endpoint.parse('{}'), throwsA(isA<LinkError>()));
    final json =
        '{"ips":["10.0.0.1"],"port":48761,"pin":"${'a' * 64}","code":"${'b' * 16}"}';
    expect(Endpoint.parse(json).port, 48761);
    expect(
      () => Endpoint.parse(json.replaceFirst('{', '{"extra":1,')),
      throwsA(isA<LinkError>()),
    );
  });
  for (final scale in [1.0, 1.6]) {
    testWidgets('Pairing and manual form at $scale', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        NexusApp(session: Session(), preview: const SizedBox()),
      );
      expect(find.text('NOT PAIRED'), findsOneWidget);
      await preview(tester, 'pairing-$scale');
      await tester.ensureVisible(find.text('ENTER MANUALLY'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ENTER MANUALLY'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(4));
      await preview(tester, 'manual-$scale');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        NexusApp(key: UniqueKey(), session: DemoSession()),
      );
      expect(find.text('APPS'), findsOneWidget);
      expect(find.text('12 ms'), findsOneWidget);
      await preview(tester, 'home-$scale');
      expect(tester.takeException(), isNull);
    });
  }
}

// Optional local renders for review. Never capture a real camera or device.
Future<void> preview(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('PREVIEWS')) return;
  await tester.pumpAndSettle();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byType(RepaintBoundary).first,
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/previews/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

class DemoSession extends Session {
  DemoSession() {
    phase = Phase.connected;
    pc = 'TEST-PC';
    latency = 12;
  }
  @override
  bool get paired => true;
}

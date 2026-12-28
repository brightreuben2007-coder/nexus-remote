import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:nexus_remote/core/theme/accent.dart';
import 'package:nexus_remote/app.dart';
import 'package:nexus_remote/features/gamepad/controls.dart';
import 'package:nexus_remote/features/gamepad/editor.dart';
import 'package:nexus_remote/features/gamepad/profiles.dart';
import 'package:nexus_remote/core/network/timing.dart';
import 'package:nexus_remote/features/gamepad/gamepad.dart';
import 'package:nexus_remote/features/gamepad/paint.dart';
import 'package:nexus_remote/core/network/link.dart';
import 'package:nexus_remote/features/connection/session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Mean RTT and mean adjacent jitter use a rolling 30 samples', () {
    final t = Timing();
    expect(t.jitter, isNull);
    t.add(1000);
    t.add(5000);
    t.add(3000);
    expect(t.average, 3);
    expect(t.jitter, 3);
    for (var i = 0; i < 30; i++) {
      t.add(2500);
    }
    expect(t.count, 30);
    expect(t.average, 2.5);
    expect(t.jitter, 0);
  });
  test('Stored slots are independent and unsafe positions fall back', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final profiles = Profiles()..active = 1;
    final p = profiles.current;
    p.sensitivity = 1.5;
    p.deadZone = .25;
    p.rumble = 0;
    p.placements['a'] = const Placement(.65, .65, 1.1, .55);
    await profiles.save();
    final loaded = await Profiles.load();
    expect(loaded.active, 1);
    expect(loaded.current.sensitivity, 1.5);
    expect(loaded.current.rumble, 0);
    expect(loaded.slots[0].placements, isEmpty);
    const size = Size(780, 360);
    final layout = Layout(size, loaded.current);
    expect(layout.fallback, isFalse);
    expect(layout.opacity['a'], .55);
    expect(layout.hit(const Offset(507, 234))?.key, 'a');
    final stick = layout.zones['leftStick']!;
    final controls = Controls()..profile = loaded.current;
    controls.down(1, stick, stick.center, Duration.zero);
    controls.move(1, stick.center + const Offset(10, 0));
    expect(controls.snapshot['lx'], 0);
    controls.move(1, stick.center + const Offset(33.15, 0));
    expect(controls.snapshot['lx'], closeTo(1, .001));
    p.placements['a'] = const Placement(.5, .47, 1, 1);
    expect(Layout(size, p).fallback, isTrue);
    p.placements['a'] = const Placement(.01, .99, 1, 1);
    expect(Layout(size, p).fallback, isTrue);
  });
  testWidgets('Editor drags a control, previews opacity and saves a copy', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(780, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final initial = PadProfile();
    PadProfile? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PadEditor(
            initial: initial,
            session: DemoSession(),
            cancel: () {},
            save: (p) async {
              result = p;
              return true;
            },
          ),
        ),
      ),
    );
    await tester.dragFrom(const Offset(663, 180), const Offset(-90, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SIZE'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Slider));
    await tester.pumpAndSettle();
    await preview(tester, 'editor');
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    expect(initial.placements, isEmpty);
    expect(result!.placements['a']!.x, lessThan(.82));
    expect(result!.placements['a']!.opacity, lessThan(1));
  });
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
  test(
    'Custom accents exclude black and white and keep pressed labels readable',
    () {
      for (final value in [
        '#000000',
        'FFFFFF',
        '#ffffff',
        'nothex',
        '12345',
        '00000000',
      ]) {
        expect(AccentPair.parse(value), isNull);
      }
      for (final value in [
        '#000001',
        '#FFFFFE',
        '#0000FF',
        '#99ff12',
        ...presets.values.map((v) => v.toRadixString(16).padLeft(6, '0')),
      ]) {
        final pair = AccentPair.parse(value)!;
        expect(pair.highlight.computeLuminance(), greaterThan(.225));
        expect(
          pair.fill.computeLuminance(),
          lessThan(pair.highlight.computeLuminance()),
        );
        expect(
          hex(AccentPair.parse(hex(pair.highlight))!.fill),
          hex(pair.fill),
        );
      }
      expect(hex(AccentPair.parse('ff6a00')!.fill), 'B94700');
    },
  );

  testWidgets('Choose a custom color, reject white and reload after restart', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(NexusApp(session: DemoSession()));
    await tester.ensureVisible(find.text('ACCENT COLOR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ACCENT COLOR'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '#ffffff');
    await tester.pumpAndSettle();
    expect(find.textContaining('Black and white'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '#48CCAA');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('APPLY COLOR'));
    await tester.pumpAndSettle();
    await preview(tester, 'accent');
    await tester.tap(find.text('APPLY COLOR'));
    await tester.pumpAndSettle();
    expect(hex(accentPreference.value.highlight), '48CCAA');
    final restored = AccentPreference();
    await restored.load();
    expect(hex(restored.value.highlight), '48CCAA');
    await tester.pumpWidget(const SizedBox());
    accentPreference.value = AccentPair.original;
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
  for (final size in const [
    Size(780, 360),
    Size(550, 270),
    Size(680, 320),
    Size(840, 360),
    Size(1024, 640),
  ]) {
    testWidgets('Pad geometry and multi-touch $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final layout = Layout(size);
      final controls = Controls();
      for (final a in layout.zones.values) {
        expect(a.size.shortestSide, greaterThanOrEqualTo(48));
        expect(
          a.rect.left >= 0 &&
              a.rect.top >= 0 &&
              a.rect.right <= size.width &&
              a.rect.bottom <= size.height,
          isTrue,
          reason: a.key,
        );
        for (final b in layout.zones.values) {
          if (a == b) continue;
          final overlap = a.round && b.round
              ? (a.center - b.center).distance <
                    (a.size.width + b.size.width) / 2
              : a.rect.overlaps(b.rect);
          expect(overlap, isFalse, reason: '${a.key} vs ${b.key}');
        }
      }
      final stick = layout.zones['leftStick']!;
      final trigger = layout.zones['rt']!;
      final button = layout.zones['a']!;
      controls.down(1, stick, stick.center, Duration.zero);
      controls.move(1, stick.center + const Offset(1, 1));
      expect(controls.snapshot['lx'], 0);
      controls.move(1, stick.center + const Offset(42, -42));
      controls.down(2, trigger, trigger.center, Duration.zero);
      controls.move(2, trigger.center + Offset(0, trigger.size.height * .8));
      controls.down(3, button, button.center, Duration.zero);
      expect(controls.snapshot['lx'], closeTo(.707, .001));
      expect(controls.snapshot['ly'], closeTo(.707, .001));
      expect(controls.snapshot['rt'], closeTo(.5, .001));
      expect(controls.buttons, contains('a'));
      await tester.pumpWidget(
        RepaintBoundary(
          child: ColoredBox(
            color: const Color(0xff161513),
            child: CustomPaint(
              painter: PadPainter(layout, controls, DemoSession()),
            ),
          ),
        ),
      );
      await preview(tester, 'gamepad-${size.width.round()}');
      controls.reset();
      expect(controls.buttons, isEmpty);
      expect(controls.snapshot['rt'], 0);
    });
  }
  testWidgets('A heartbeat cannot delay steering just after a button press', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(788, 364);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const channel = MethodChannel('nexus/display');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final session = DemoSession();
    await tester.pumpWidget(
      MaterialApp(
        home: Gamepad(
          session,
          nowMicros: () => tester.binding.clock.now().microsecondsSinceEpoch,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 20));
    final stick = await tester.startGesture(const Offset(124, 130));
    await tester.pump(const Duration(milliseconds: 45));
    final button = await tester.startGesture(const Offset(667, 180));
    await tester.pump(const Duration(milliseconds: 11));
    await stick.moveBy(const Offset(50, 0));
    expect(session.last['lx'], 1.0);
    expect(session.last['buttons'], contains('a'));
    final before = session.last;
    await tester.pump(const Duration(milliseconds: 80));
    expect(identical(before, session.last), isFalse);
    await button.up();
    await stick.up();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Raw pointer ownership, cancel, trigger tap, pause and menu', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(788, 364);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const channel = MethodChannel('nexus/display');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final session = DemoSession();
    await tester.pumpWidget(
      MaterialApp(
        home: Gamepad(
          session,
          nowMicros: () => tester.binding.clock.now().microsecondsSinceEpoch,
        ),
      ),
    );
    final stick = await tester.startGesture(const Offset(124, 130), pointer: 1);
    await stick.moveBy(const Offset(50, 0));
    final trigger = await tester.startGesture(
      const Offset(718, 34),
      pointer: 2,
    );
    await trigger.moveBy(const Offset(0, 44));
    final a = await tester.startGesture(const Offset(667, 180), pointer: 3);
    await tester.pump(const Duration(milliseconds: 80));
    expect(session.last['lx'], 1.0);
    expect(session.last['rt'], greaterThan(.5));
    expect(session.last['buttons'], contains('a'));
    await a.cancel();
    expect(session.last['lx'], 0);
    expect(session.last['rt'], 0);
    expect(session.last['buttons'], isEmpty);
    await stick.up();
    await trigger.up();
    await tester.tapAt(const Offset(70, 34));
    await tester.pump(const Duration(milliseconds: 20));
    expect(session.last['lt'], 1);
    await tester.pump(const Duration(milliseconds: 60));
    expect(session.last['lt'], 0);
    final b = await tester.startGesture(const Offset(721, 137));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(session.last['buttons'], isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await b.up();
    final menu = await tester.startGesture(const Offset(394, 170));
    await tester.pump(const Duration(milliseconds: 610));
    expect(find.text('EXIT PAD'), findsOneWidget);
    await menu.up();
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('Hold Menu, then Exit Pad returns to the dashboard at neutral', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(788, 364);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const display = MethodChannel('nexus/display');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final awake = <bool>[];
    messenger.setMockMethodCallHandler(display, (call) async {
      if (call.method == 'awake') awake.add(call.arguments as bool);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(display, null));
    final session = DemoSession();
    await tester.pumpWidget(NexusApp(session: session));
    await tester.ensureVisible(find.text('PAD'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PAD'));
    await tester.pumpAndSettle();
    expect(find.byType(Gamepad), findsOneWidget);
    const center = Offset(394, 170);
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('EXIT PAD'), findsNothing);
    final menu = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 590));
    expect(find.text('EXIT PAD'), findsNothing);
    await tester.pump(const Duration(milliseconds: 20));
    await menu.up();
    await tester.tap(find.text('PROFILES & TUNING'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('SLOT 02'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SLOT 02'));
    await tester.pump(const Duration(milliseconds: 300));
    expect((await Profiles.load()).active, 1);
    await tester.ensureVisible(find.text('EDIT LAYOUT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EDIT LAYOUT'));
    await tester.pumpAndSettle();
    expect(find.byType(PadEditor), findsOneWidget);
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('EXIT PAD'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EXIT PAD'));
    await tester.pumpAndSettle();
    expect(find.byType(Gamepad), findsNothing);
    expect(find.text('PAD'), findsOneWidget);
    expect(awake, [true, false]);
    expect(session.last['buttons'], isEmpty);
    expect(session.last['lx'], 0);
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
  Map<String, dynamic> last = {};
  @override
  void sendPad(Map<String, dynamic> state) {
    last = state;
  }

  DemoSession() {
    phase = Phase.connected;
    pc = 'TEST-PC';
    latency = 12;
  }
  @override
  bool get paired => true;
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_remote/features/screen/zoom_surface.dart';

void main() {
  testWidgets('Zoom around tap, pan, reset and pinch without PC input', (
    tester,
  ) async {
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ZoomSurface(
            aspect: 16 / 9,
            settings: () => opened = true,
            child: const ColoredBox(color: Colors.black),
          ),
        ),
      ),
    );
    double scale() => tester
        .widget<Transform>(find.byKey(const ValueKey('desktop-zoom')))
        .transform
        .getMaxScaleOnAxis();
    expect(scale(), 1);
    const focal = Offset(550, 310);
    await tester.tapAt(focal);
    await tester.pump(const Duration(milliseconds: 90));
    await tester.tapAt(focal);
    await tester.pumpAndSettle();
    expect(scale(), closeTo(3, .001));
    final image = find.byType(ColoredBox).last;
    final origin = tester.getTopLeft(image);
    expect(origin.dx, lessThan(-800));
    await tester.dragFrom(const Offset(420, 300), const Offset(190, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(image).dx, greaterThan(origin.dx));
    await tester.tap(find.text('3.0×'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Stream settings'));
    expect(opened, isTrue);
    await tester.tap(find.byTooltip('Reset zoom'));
    await tester.pumpAndSettle();
    expect(scale(), 1);
    final a = await tester.startGesture(const Offset(380, 300));
    final b = await tester.startGesture(const Offset(420, 300));
    await a.moveTo(const Offset(340, 300));
    await b.moveTo(const Offset(460, 300));
    await tester.pump();
    await a.moveTo(const Offset(10, 300));
    await b.moveTo(const Offset(790, 300));
    await tester.pump();
    expect(scale(), inInclusiveRange(2, 8));
    await a.up();
    await b.up();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  });
}

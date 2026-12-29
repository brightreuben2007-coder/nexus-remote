import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'core/theme/accent.dart';

class LaunchSequence extends StatefulWidget {
  const LaunchSequence({super.key, required this.child});
  final Widget child;

  @override
  State<LaunchSequence> createState() => _LaunchState();
}

class _LaunchState extends State<LaunchSequence>
    with SingleTickerProviderStateMixin {
  late final AnimationController clock = AnimationController(
    vsync: this,
    duration: const Duration(microseconds: 4333333),
  );
  bool done = false;
  @override
  void initState() {
    super.initState();
    clock.forward().whenComplete(finish);
  }

  void finish() {
    if (!mounted || done) return;
    clock.stop();
    setState(() => done = true);
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (done || MediaQuery.disableAnimationsOf(context)) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(child: AbsorbPointer(child: widget.child)),
        Semantics(
          label: 'Skip NEXUS intro',
          button: true,
          child: GestureDetector(
            onTap: finish,
            behavior: HitTestBehavior.opaque,
            child: FadeTransition(
              opacity: Tween<double>(
                begin: 1,
                end: 0,
              ).animate(clock.drive(CurveTween(curve: const Interval(.93, 1)))),
              child: RepaintBoundary(
                child: CustomPaint(painter: _LaunchPainter(clock)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LaunchPainter extends CustomPainter {
  _LaunchPainter(this.clock)
    : super(repaint: Listenable.merge([clock, accentPreference]));
  final AnimationController clock;
  @override
  bool shouldRepaint(_LaunchPainter old) => old.clock != clock;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(Colors.black, BlendMode.src);
    final t = clock.value * 13 / 3;
    final unit = math.min(size.width / 360, size.height / 640);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(unit);
    final hue = accentPreference.value.highlight;
    final secondary = HSLColor.fromColor(hue)
        .withHue((HSLColor.fromColor(hue).hue + 248) % 360)
        .toColor();
    final hair = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white38;
    final white = Paint()..color = Colors.white;
    double phase(double start, double end) =>
        ((t - start) / (end - start)).clamp(0.0, 1.0);
    void spark(double x, double y, double stretch, {double angle = 0}) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      final pill = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: 32, height: 32 + stretch),
        const Radius.circular(16),
      );
      canvas.drawRRect(
        pill,
        Paint()
          ..color = hue
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24),
      );
      canvas.drawRRect(pill, white);
      canvas.restore();
    }

    void ring(double r) {
      final bounds = Rect.fromCircle(center: Offset.zero, radius: r);
      canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..shader = SweepGradient(
            colors: [hue, Colors.white, hue, secondary, hue],
            transform: GradientRotation(5 * t),
          ).createShader(bounds),
      );
    }

    void title(String text, double y, double opacity) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: Colors.white.withValues(alpha: opacity),
            fontFamily: 'Plex',
            fontSize: 19,
            letterSpacing: 4,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(canvas, Offset(-painter.width / 2, y));
      painter.dispose();
    }

    if (t < .72) {
      final f = phase(.14, .72);
      ring(116 - 12 * f);
      if (f > 0) {
        canvas.scale(math.min(1, f * 6));
        spark(
          92 * math.sin(f * math.pi),
          140 * f * f,
          26 * math.sin(f * math.pi),
          angle: -.65,
        );
      }
    } else if (t < 1.48) {
      final f = phase(.72, 1.48);
      canvas.translate(0, 155);
      canvas.save();
      canvas.clipRect(const Rect.fromLTWH(-600, -800, 1200, 800));
      for (int i = 1; i < 6; i++) {
        canvas.drawCircle(Offset.zero, i * (62 + 40 * f), hair);
      }
      final r = 210 + 220 * f;
      final arc = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 60
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, hue, secondary],
        ).createShader(Rect.fromLTWH(-r, -r - 30, r * 2, 180));
      canvas.drawCircle(
        Offset.zero,
        r,
        arc..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
      );
      canvas.drawCircle(Offset.zero, r, arc..maskFilter = null);
      canvas.restore();
      canvas.drawLine(const Offset(-550, 0), const Offset(550, 0), hair);
      spark(95 * math.sin(math.pi * f), -16 - 68 * 4 * f * (1 - f), 0);
    } else if (t < 2.31) {
      final f = phase(1.48, 2.31);
      final y = 155 - 182 * Curves.easeOut.transform(phase(1.48, 1.83));
      final points = [
        Offset(-66, y),
        Offset(26, y - 24),
        Offset(66, y),
        Offset(-26, y + 24),
      ];
      final top = Path()..addPolygon(points, true);
      for (final p in points) {
        canvas.drawLine(p, Offset(p.dx, 650), hair);
      }
      canvas.drawPath(
        top,
        Paint()
          ..shader = LinearGradient(colors: [secondary, hue, Colors.white])
              .createShader(top.getBounds())
          ..color = Colors.white.withValues(alpha: 1 - phase(1.6, 2.06)),
      );
      canvas.drawPath(top, hair);
      spark(
        -37 * math.sin(f * math.pi),
        y - 16 - 125 * 4 * f * (1 - f),
        18 * f,
      );
    } else if (t < 3.26) {
      final f = phase(2.31, 3.26);
      final p = Offset.zero.translate(
        0,
        -43 - 150 * math.sin(f * math.pi) + 155 * f * f,
      );
      canvas.drawPath(
        Path()
          ..moveTo(-400, 280)
          ..lineTo(p.dx, p.dy)
          ..lineTo(-380, 380)
          ..close(),
        Paint()..color = hue.withValues(alpha: 1 - phase(2.39, 2.66)),
      );
      spark(p.dx, p.dy, 52 * f);
      title('NEXUS', 135, phase(2.31, 2.56) * (1 - phase(2.92, 3.2)));
    } else {
      final f = phase(3.26, 4.33);
      for (int i = 0; i < 5; i++) {
        canvas.drawCircle(Offset.zero, 32 + f * 410 + i * 52, hair);
      }
      ring(32 + 84 * Curves.easeOut.transform(f));
      title('NEXUS', -14, phase(3.36, 3.78));
    }
  }
}

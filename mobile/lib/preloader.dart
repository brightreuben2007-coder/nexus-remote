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
      final halo = Rect.fromCenter(
        center: Offset.zero,
        width: 140,
        height: 140 + stretch,
      );
      canvas.drawOval(
        halo,
        Paint()
          ..shader = RadialGradient(
            colors: [hue.withValues(alpha: .68), hue.withValues(alpha: 0)],
          ).createShader(halo),
      );
      canvas.drawRRect(pill, white);
      canvas.restore();
    }

    void ring(double r, double alpha) {
      final bounds = Rect.fromCircle(center: Offset.zero, radius: r);
      canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..shader = SweepGradient(
            colors: [
              hue,
              Colors.white,
              hue,
              secondary,
              hue,
            ].map((c) => c.withValues(alpha: alpha)).toList(),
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

    double ease(double a, double b) => Curves.easeInOut.transform(phase(a, b));
    void lines(double opacity) {
      hair.color = Colors.white.withValues(alpha: .38 * opacity);
    }

    // Android hands off a 288 dp splash drawable. Align its 108-unit
    // viewport with the first ring before revealing the original sequence.
    if (t < .42) {
      final reveal = ease(.08, .42);
      final start = math.min(288 / 108 / unit, 116 / 29);
      final scale = start + (116 / 29 - start) * reveal;
      canvas.save();
      canvas.scale(scale);
      final alpha = 1 - ease(.17, .42);
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: 29),
        -math.pi / 18,
        5 * math.pi / 3,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 4 - 3 * reveal
          ..color = Color.lerp(
            const Color(0xffff6a00),
            hue,
            reveal,
          )!.withValues(alpha: alpha),
      );
      canvas.drawCircle(
        const Offset(22.2, -18.6),
        4,
        Paint()..color = Colors.white.withValues(alpha: alpha),
      );
      final zoom = Curves.easeInCubic.transform(phase(.045, .37));
      canvas.scale(1 + zoom * 11);
      canvas.translate(-54, -54);
      final mark = Path()
        ..moveTo(35, 68)
        ..lineTo(42, 40)
        ..lineTo(50, 40)
        ..lineTo(60, 55)
        ..lineTo(64, 40)
        ..lineTo(72, 40)
        ..lineTo(65, 68)
        ..lineTo(57, 68)
        ..lineTo(47, 53)
        ..lineTo(43, 68)
        ..close();
      canvas.drawPath(
        mark,
        Paint()..color = Colors.white.withValues(alpha: 1 - ease(.12, .33)),
      );
      canvas.restore();
    }
    if (t < .91) {
      ring(
        116 - 12 * ease(.14, .65) + 85 * ease(.65, .91),
        ease(.17, .42) * (1 - ease(.6, .91)),
      );
    }
    if (t > .56 && t < 1.72) {
      final f = phase(.56, 1.72);
      final alpha = ease(.56, .84) * (1 - ease(1.29, 1.72));
      lines(alpha);
      canvas.save();
      canvas.translate(0, 155);
      canvas.save();
      canvas.clipRect(const Rect.fromLTWH(-600, -800, 1200, 800));
      for (int i = 1; i < 6; i++) {
        canvas.drawCircle(Offset.zero, i * (54 + 50 * f), hair);
      }
      final r = 174 + 295 * f;
      final bounds = Rect.fromCircle(center: Offset.zero, radius: r + 60);
      final shade = hue.withValues(alpha: 0);
      canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 120
          ..shader = RadialGradient(
            colors: [
              shade,
              secondary.withValues(alpha: .12 * alpha),
              secondary.withValues(alpha: alpha),
              hue.withValues(alpha: alpha),
              Colors.white.withValues(alpha: alpha),
              shade,
            ],
            stops: [
              (r - 60) / (r + 60),
              (r - 31) / (r + 60),
              (r - 29) / (r + 60),
              r / (r + 60),
              (r + 28) / (r + 60),
              1,
            ],
          ).createShader(bounds),
      );
      canvas.restore();
      canvas.drawLine(const Offset(-550, 0), const Offset(550, 0), hair);
      canvas.restore();
    }
    final y = 155 - 182 * ease(1.48, 1.93);
    if (t > 1.31 && t < 2.55) {
      final alpha = ease(1.31, 1.57) * (1 - ease(2.19, 2.55));
      lines(alpha);
      final depth = 24 * ease(1.35, 1.69);
      final points = [
        Offset(-66, y),
        Offset(26, y - depth),
        Offset(66, y),
        Offset(-26, y + depth),
      ];
      final top = Path()..addPolygon(points, true);
      for (final p in points) {
        canvas.drawLine(p, Offset(p.dx, 650), hair);
      }
      if (depth > 0) {
        canvas.drawPath(
          top,
          Paint()
            ..shader = LinearGradient(
              colors: [secondary, hue, Colors.white]
                  .map(
                    (c) => c.withValues(alpha: alpha * (1 - ease(1.68, 2.15))),
                  )
                  .toList(),
            ).createShader(top.getBounds()),
        );
      }
      canvas.drawPath(top, hair);
    }

    // Each flight ends at the next launch point. The last impact seeds the rings.
    if (t > .14 && t < 3.39) {
      canvas.save();
      if (t < .72) {
        final f = phase(.14, .72);
        canvas.scale(ease(.14, .29));
        spark(
          92 * math.sin(f * math.pi),
          139 * f * f,
          26 * math.sin(f * math.pi),
          angle: -.65,
        );
      } else if (t < 1.48) {
        final f = phase(.72, 1.48);
        spark(-83 * math.sin(math.pi * f), 139 - 272 * f * (1 - f), 0);
      } else if (t < 2.31) {
        final f = phase(1.48, 2.31);
        spark(46 * math.sin(f * math.pi), y - 16 - 500 * f * (1 - f), 18 * f);
      } else {
        final f = phase(2.31, 3.26);
        final end = 155 * ease(2.86, 3.26);
        final p = Offset(
          0,
          -43 - 150 * math.sin(f * math.pi) + end + 43 * f * f,
        );
        canvas.drawPath(
          Path()
            ..moveTo(-400, 280)
            ..lineTo(p.dx, p.dy)
            ..lineTo(-380, 380)
            ..close(),
          Paint()
            ..color = hue.withValues(
              alpha: ease(2.31, 2.44) * (1 - ease(2.44, 2.76)),
            ),
        );
        canvas.translate(p.dx, p.dy);
        canvas.scale(1 - ease(3.21, 3.39));
        spark(0, 0, 18 + 34 * f);
      }
      canvas.restore();
    }
    if (t > 3.19) {
      final f = phase(3.19, 4.33);
      final alpha = ease(3.19, 3.39);
      canvas.translate(0, 155 * (1 - ease(3.26, 3.89)));
      for (int i = 0; i < 5; i++) {
        lines(alpha * ease(3.19 + i * .06, 3.35 + i * .06));
        canvas.drawCircle(Offset.zero, 16 + f * 410 + i * 52, hair);
      }
      ring(16 + 100 * Curves.easeOut.transform(f), alpha);
      title('NEXUS', -14, ease(3.43, 3.83));
    }
  }
}

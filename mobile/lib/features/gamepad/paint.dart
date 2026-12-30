import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/panel.dart';
import '../connection/session.dart';
import 'controls.dart';

class PadPainter extends CustomPainter {
  PadPainter(
    this.layout,
    this.controls,
    this.session, {
    this.lift = const {},
    this.holdProgress = 0,
  });
  final double holdProgress;
  final Map<String, double> lift;
  final Layout layout;
  final Controls controls;
  final Session session;
  late Canvas canvas;
  late double s;
  Offset limit(Offset v, double length) =>
      v.distance <= length ? v : v / v.distance * length;

  Paint fill(Color c) => Paint()..color = c;
  Paint line(Color c, [double weight = 1.5]) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = weight
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void text(
    String value,
    Offset at,
    double size, {
    Color? color,
    double? width,
    bool mono = false,
  }) {
    final style = mono
        ? readout.copyWith(color: color, fontSize: size)
        : label(size).copyWith(color: color);
    final painter = TextPainter(
      text: TextSpan(text: value, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: width ?? double.infinity);
    painter.paint(canvas, at - Offset(painter.width / 2, painter.height / 2));
    painter.dispose();
  }

  Path cut(Rect r, double bevel) {
    final a = r.left, b = r.top, x = r.right, y = r.bottom, d = bevel;
    return Path()
      ..moveTo(a + d, b)
      ..lineTo(x - d, b)
      ..lineTo(x, b + d)
      ..lineTo(x, y - d)
      ..lineTo(x - d, y)
      ..lineTo(a + d, y)
      ..lineTo(a, y - d)
      ..lineTo(a, b + d)
      ..close();
  }

  void key(Zone zone) {
    final k = zone.key;
    final analog = k == 'lt' || k == 'rt';
    final small = k == 'ls' || k == 'rs';
    final active = controls.contact(k) != null || controls.pulses.contains(k);
    final base = zone.rect.deflate(small ? 4 : 2);
    final depth = active ? 2.0 : 2.0 * (lift[k] ?? 0);
    final r = base.translate(0, depth);
    final face = zone.round
        ? (Path()..addOval(r))
        : cut(r, k == 'menu' ? 6 : 9);
    canvas.drawPath(face.shift(Offset(0, 3 - depth)), line(well, 5));
    canvas.drawPath(face, fill(active && !analog ? pressed : surface));
    if (analog) {
      final p = controls.pressure(k);
      canvas.save();
      canvas.clipPath(face);
      canvas.drawRect(
        Rect.fromLTRB(r.left, r.bottom - p * r.height, r.right, r.bottom),
        fill(pressed),
      );
      for (var i = 1; i < 5; i++) {
        final y = r.bottom - r.height * i / 5;
        final edge = k == 'lt' ? r.right - 9 : r.left + 9;
        canvas.drawLine(
          Offset(edge - 2, y),
          Offset(edge + 2, y),
          line(active ? ink : outline, 1),
        );
      }
      canvas.restore();
    }
    canvas.drawPath(face, line(active ? accent : outline, active ? 2.4 : 1.6));
    if (zone.round) {
      canvas.drawArc(
        r.deflate(4),
        math.pi * 1.09,
        math.pi * .61,
        false,
        line(active ? accent : lampOff, 1),
      );
    }
    if (k == 'menu') {
      text('MENU', r.center.translate(0, -6), 16, width: r.width - 4);
      text(
        'HOLD',
        r.center.translate(0, 9),
        10,
        mono: true,
        color: active ? ink : muted,
      );
      if (active) {
        final start = Offset(r.left + 8, r.bottom - 3);
        canvas.drawLine(
          start,
          start.translate((r.width - 16) * holdProgress, 0),
          line(ink, 2),
        );
      }
      return;
    }
    if (layout.model.sony && const {'a', 'b', 'x', 'y'}.contains(k)) {
      final radius = r.width * .225;
      final edge = line(ink, 2.25 * s);
      final c = r.center;
      if (k == 'b') {
        canvas.drawCircle(c, radius, edge);
      } else if (k == 'x') {
        canvas.drawRect(Rect.fromCircle(center: c, radius: radius * .88), edge);
      } else if (k == 'a') {
        final d = radius * .78;
        canvas.drawLine(c + Offset(-d, -d), c + Offset(d, d), edge);
        canvas.drawLine(c + Offset(-d, d), c + Offset(d, -d), edge);
      } else {
        canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy - radius)
            ..lineTo(c.dx + radius, c.dy + radius * .8)
            ..lineTo(c.dx - radius, c.dy + radius * .8)
            ..close(),
          edge,
        );
      }
      return;
    }
    final title = layout.model.legend(k);
    final font = small
        ? 16.0
        : zone.round
        ? 29.0
        : 21.0;
    text(title, r.center, font * s.clamp(.85, 1.4), width: r.width - 4);
  }

  void stick(Zone zone) {
    final c = controls.contact(zone.key);
    final center = zone.center;
    final radius = zone.size.width / 2;
    final vector = c?.vector ?? Offset.zero;
    final anchor = center + limit((c?.origin ?? center) - center, radius * .18);
    final knob =
        center + limit(anchor - center + vector * radius * .42, radius * .45);
    canvas.drawCircle(center, radius, fill(well));
    canvas.drawCircle(center, radius - 1, line(outline, 2));
    canvas.drawCircle(center, radius - 6, line(surface, 5));
    for (var i = 0; i < 32; i++) {
      final v = Offset.fromDirection(i * math.pi / 16);
      canvas.drawLine(
        center + v * (radius - 10),
        center + v * (radius - (i % 8 == 0 ? 16 : 12)),
        line(i % 8 == 0 ? muted : outline, 1.2),
      );
    }
    if (vector.distance > .02) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius - 4),
        vector.direction - .43,
        .86,
        false,
        line(accent, 4),
      );
    }
    final inner = radius * .51;
    canvas.drawCircle(knob + const Offset(0, 3), inner + 2, fill(background));
    canvas.drawCircle(knob, inner, fill(surface));
    canvas.drawCircle(knob, inner, line(c == null ? outline : accent, 1.8));
    canvas.drawCircle(knob, inner - 5, line(lampOff, 1));
    for (var x = -2; x <= 2; x++) {
      for (var y = -2; y <= 2; y++) {
        if (x * x + y * y < 6) {
          canvas.drawCircle(
            knob + Offset(x * inner * .21, y * inner * .21),
            1.1,
            fill(c == null ? outline : muted),
          );
        }
      }
    }
    if (vector.distance > .02) {
      canvas.save();
      canvas.translate(knob.dx, knob.dy);
      canvas.rotate(vector.direction);
      final d = inner - 7;
      canvas.drawPath(
        Path()
          ..moveTo(d, 0)
          ..lineTo(d - 9, -7)
          ..lineTo(d - 6, 0)
          ..lineTo(d - 9, 7)
          ..close(),
        fill(accent),
      );
      canvas.restore();
    }
  }

  void dpad(Zone zone) {
    canvas.save();
    canvas.translate(zone.center.dx, zone.center.dy);
    canvas.scale(zone.size.width / 126);
    final cross = Path();
    for (var i = 0; i < 4; i++) {
      for (final p in const [
        Offset(-20, -20),
        Offset(-20, -52),
        Offset(-14, -58),
        Offset(14, -58),
        Offset(20, -52),
      ]) {
        final v = Offset.fromDirection(
          p.direction + i * math.pi / 2,
          p.distance,
        );
        if (i == 0 && p.dx == -20 && p.dy == -20) {
          cross.moveTo(v.dx, v.dy);
        } else {
          cross.lineTo(v.dx, v.dy);
        }
      }
    }
    cross.close();
    canvas.drawPath(cross.shift(const Offset(0, 3)), line(well, 6));
    canvas.drawPath(cross, fill(surface));
    canvas.drawPath(cross, line(outline, 2));
    for (final name in ['up', 'right', 'down', 'left']) {
      final on = controls.buttons.contains(name);
      if (on) {
        canvas.drawPath(
          cut(const Rect.fromLTWH(-18, -56, 36, 42), 5),
          fill(pressed),
        );
      }
      canvas.drawPath(
        Path()
          ..moveTo(0, -46)
          ..lineTo(8, -35)
          ..lineTo(-8, -35)
          ..close(),
        fill(on ? ink : muted),
      );
      canvas.rotate(math.pi / 2);
    }
    canvas.drawCircle(Offset.zero, 8, fill(well));
    canvas.drawCircle(Offset.zero, 7, line(outline, 1));
    canvas.restore();
  }

  void status(Size size) {
    final r = layout.status;
    final center = r.center;
    final w = r.width;
    canvas.drawPath(cut(r, 6), line(outline));
    canvas.drawCircle(
      Offset(r.left + 16, center.dy),
      5,
      fill(session.phase == Phase.connected ? accent : lampOff),
    );
    final divider = r.left + w * .66;
    final arrow = Offset(divider - 11, center.dy);
    canvas.drawPath(
      Path()
        ..moveTo(arrow.dx - 4, arrow.dy - 2)
        ..relativeLineTo(4, 4)
        ..relativeLineTo(4, -4),
      line(accent, 2),
    );
    canvas.drawLine(
      Offset(divider, center.dy - 9),
      Offset(divider, center.dy + 9),
      line(outline),
    );
    text(
      '${layout.model.short}  /  ${session.pc.toUpperCase()}',
      Offset((r.left + divider) / 2 + 3, center.dy),
      15 * s.clamp(.84, 1.3),
      width: math.max(1, w * .66 - 52),
    );
    text(
      session.latency == null ? '--' : '${session.latency} ms',
      Offset((r.right + divider) / 2, center.dy),
      13 * s.clamp(.84, 1.3),
      mono: true,
      width: w * .34 - 6,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    this.canvas = canvas;
    s = layout.scale;
    status(size);
    for (final z in layout.zones.values) {
      final opacity = layout.opacity[z.key] ?? 1.0;
      if (opacity < 1) {
        canvas.saveLayer(
          z.rect.inflate(8),
          Paint()..color = ink.withValues(alpha: opacity),
        );
      }
      if (z.key.endsWith('Stick')) {
        stick(z);
      } else if (z.key == 'dpad') {
        dpad(z);
      } else {
        key(z);
      }
      if (opacity < 1) canvas.restore();
    }
  }

  @override
  bool shouldRepaint(PadPainter oldDelegate) => true;
}

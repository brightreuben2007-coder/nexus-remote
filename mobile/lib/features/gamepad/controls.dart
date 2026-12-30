import 'dart:math' as math;
import 'dart:ui';

import 'profiles.dart';

class Zone {
  final String key;
  final Offset center;
  final Size size;
  final bool round;
  Zone(this.key, this.center, this.size, this.round);
  Rect get rect =>
      Rect.fromCenter(center: center, width: size.width, height: size.height);
  bool contains(Offset p) =>
      round ? (p - center).distance <= size.width / 2 : rect.contains(p);
}

class Layout {
  final Size size;
  final Map<String, Zone> zones = {};
  late final double scale;
  late final Rect status;
  final opacity = <String, double>{};
  bool fallback = false;
  final PadModel model;
  Layout(this.size, [PadProfile? profile])
    : model = profile?.model ?? PadModel.xbox360 {
    final w = size.width, h = size.height;
    scale = math.min(w / 780, h / 360);
    final s = scale;
    void add(String name, double x, double y, double width, [double? height]) {
      final center = Offset(
        x < 260
            ? x * s + (w - 780 * s) * .12
            : x > 520
            ? w - (780 - x) * s - (w - 780 * s) * .12
            : w / 2 + (x - 390) * s,
        h / 2 + (y - 180) * s,
      );
      zones[name] = Zone(
        name,
        center,
        Size(math.max(48, width * s), math.max(48, (height ?? width) * s)),
        height == null,
      );
    }

    add('lt', 66, 34, 92, 48);
    add('lb', 180, 34, 92, 48);
    add('rb', 600, 34, 92, 48);
    add('rt', 714, 34, 92, 48);
    add('leftStick', 120, 130, 130);
    add('rightStick', 660, 292, 116);
    add('dpad', 122, 270, 126);
    add('ls', 215, 182, 44);
    add('rs', 565, 288, 44);
    add('back', 321, 108, 100, 40);
    add('start', 459, 108, 100, 40);
    add('menu', 390, 170, 80, 32);
    add('y', 663, 94, 52);
    add('x', 609, 137, 52);
    add('b', 717, 137, 52);
    add('a', 663, 180, 52);
    // Preserve full-size targets on shorter phones. Spread the face cluster
    // vertically between the shoulder row and the right thumb well.
    if (s < 1) {
      final menu = zones['menu']!;
      zones['menu'] = Zone(
        'menu',
        Offset(
          w / 2,
          math.max(menu.center.dy, zones['back']!.rect.bottom + 28),
        ),
        menu.size,
        false,
      );
      for (final k in ['lt', 'lb', 'rt', 'rb']) {
        final z = zones[k]!;
        zones[k] = Zone(k, Offset(z.center.dx, 24), z.size, false);
      }
      final right = zones['rightStick']!;
      zones['rightStick'] = Zone(
        right.key,
        Offset(right.center.dx, h - right.size.height / 2 - 4),
        right.size,
        true,
      );
      final top = zones['rightStick']!.rect.top;
      for (final k in ['a', 'x', 'y', 'b']) {
        final z = zones[k]!;
        final mid = zones['rightStick']!.center.dx;
        final x =
            mid +
            (k == 'x'
                    ? -1
                    : k == 'b'
                    ? 1
                    : 0) *
                math.max(48.0, 54 * s);
        final y = k == 'y'
            ? 74.0
            : k == 'a'
            ? top - 26
            : (48 + top) / 2;
        zones[k] = Zone(k, Offset(x, y), z.size, true);
      }
      final left = zones['leftStick']!;
      zones[left.key] = Zone(
        left.key,
        Offset(left.center.dx, 52 + left.size.height / 2),
        left.size,
        true,
      );
      final d = zones['dpad']!;
      zones['dpad'] = Zone(
        'dpad',
        Offset(d.center.dx, h - d.size.height / 2 - 6),
        d.size,
        true,
      );
    }
    if (model.sony) {
      final stick = zones['leftStick']!;
      final pad = zones['dpad']!;
      zones[stick.key] = Zone(stick.key, pad.center, pad.size, true);
      zones[pad.key] = Zone(pad.key, stick.center, stick.size, true);
    }
    status = Rect.fromCenter(
      center: Offset(w / 2, zones['lt']!.center.dy),
      width: math.min(w - 2 * zones['lb']!.rect.right - 16, 240 * s),
      height: 36 * s.clamp(.9, 1.5),
    );
    if (profile != null && profile.placements.isNotEmpty) {
      final original = Map<String, Zone>.of(zones);
      for (final entry in profile.placements.entries) {
        final base = original[entry.key];
        if (base == null) continue;
        final p = entry.value;
        opacity[entry.key] = p.opacity;
        zones[entry.key] = Zone(
          entry.key,
          Offset(p.x * w, p.y * h),
          Size(
            math.max(48, base.size.width * p.scale),
            math.max(48, base.size.height * p.scale),
          ),
          base.round,
        );
      }
      if (zones.values.any((z) => !fits(z))) {
        fallback = true;
        zones
          ..clear()
          ..addAll(original);
      }
    }
  }

  bool fits(Zone z) {
    final r = z.rect;
    if (r.left < -.001 ||
        r.top < -.001 ||
        r.right > size.width + .001 ||
        r.bottom > size.height + .001 ||
        r.overlaps(status)) {
      return false;
    }
    for (final other in zones.values) {
      if (other.key == z.key) continue;
      if (z.round && other.round) {
        if ((z.center - other.center).distance + .001 <
            (z.size.width + other.size.width) / 2) {
          return false;
        }
      } else if (r.overlaps(other.rect)) {
        return false;
      }
    }
    return true;
  }

  Zone? hit(Offset p) {
    for (final z in zones.values) {
      if (z.contains(p)) return z;
    }
    return null;
  }
}

class Contact {
  final Zone zone;
  final Offset origin;
  final Duration started;
  Offset vector = Offset.zero;
  double pressure = 0;
  bool slid = false;
  Contact(this.zone, this.origin, this.started);
}

class Controls {
  PadProfile profile = PadProfile();
  final Map<int, Contact> touches = {};
  final Set<String> pulses = {};
  Contact? contact(String key) {
    for (final c in touches.values) {
      if (c.zone.key == key) return c;
    }
    return null;
  }

  bool down(int id, Zone zone, Offset p, Duration time) {
    if (contact(zone.key) != null) return false;
    touches[id] = Contact(zone, p, time);
    move(id, p);
    return true;
  }

  void move(int id, Offset p) {
    final c = touches[id];
    if (c == null) return;
    final key = c.zone.key;
    final delta = p - c.origin;
    if (key.endsWith('Stick')) {
      final distance = delta.distance / (c.zone.size.width * .34);
      final dead = profile.deadZone;
      c.vector = distance <= dead
          ? Offset.zero
          : delta /
                delta.distance *
                ((distance - dead) / (1 - dead) * profile.sensitivity).clamp(
                  0.0,
                  1.0,
                );
    } else if (key == 'dpad') {
      final v = (p - c.zone.center) / (c.zone.size.width / 2);
      c.vector = v.distance < .16 ? Offset.zero : v / v.distance;
    } else if (key == 'lt' || key == 'rt') {
      if (delta.dy.abs() > 3) c.slid = true;
      c.pressure = (delta.dy / (c.zone.size.height * 1.6)).clamp(0.0, 1.0);
    }
  }

  Set<String> get buttons {
    final keys = <String>{...pulses.where((k) => k != 'lt' && k != 'rt')};
    for (final c in touches.values) {
      final key = c.zone.key;
      if (key == 'dpad') {
        if (c.vector.dx.abs() > .38) {
          keys.add(c.vector.dx > 0 ? 'right' : 'left');
        }
        if (c.vector.dy.abs() > .38) keys.add(c.vector.dy > 0 ? 'down' : 'up');
      } else if (!const {
        'leftStick',
        'rightStick',
        'menu',
        'lt',
        'rt',
      }.contains(key)) {
        keys.add(key);
      }
    }
    return keys;
  }

  double pressure(String key) =>
      pulses.contains(key) ? 1.0 : contact(key)?.pressure ?? 0;
  Map<String, dynamic> get snapshot {
    final l = contact('leftStick')?.vector ?? Offset.zero;
    final r = contact('rightStick')?.vector ?? Offset.zero;
    return {
      if (profile.model.native && !profile.compatibility)
        'model': profile.model.name,
      'lx': l.dx,
      'ly': -l.dy,
      'rx': r.dx,
      'ry': -r.dy,
      'lt': pressure('lt'),
      'rt': pressure('rt'),
      'buttons': buttons.toList(),
    };
  }

  void reset() {
    touches.clear();
    pulses.clear();
  }
}

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class Placement {
  final double x, y, scale, opacity;
  const Placement(this.x, this.y, this.scale, this.opacity);
  List<double> encode() => [x, y, scale, opacity];
  factory Placement.decode(List values) {
    if (values.length != 4) throw const FormatException();
    final p = values.map((n) => (n as num).toDouble()).toList();
    if (p.any((n) => !n.isFinite) ||
        p[0] < 0 ||
        p[0] > 1 ||
        p[1] < 0 ||
        p[1] > 1 ||
        p[2] < .65 ||
        p[2] > 1.6 ||
        p[3] < .3 ||
        p[3] > 1) {
      throw const FormatException();
    }
    return Placement(p[0], p[1], p[2], p[3]);
  }
}

enum PadModel {
  xbox360('Xbox 360', '360'),
  xbone('Xbox One', 'ONE'),
  dualshock4('DualShock 4', 'DS4'),
  dualsense('DualSense', 'PS5'),
  ns2pro('Switch 2 Pro', 'PRO');

  const PadModel(this.title, this.short);
  final String title, short;
  bool get sony => this == dualshock4 || this == dualsense;
  bool get native => sony || this == ns2pro;

  String legend(String key) {
    if (sony) {
      final text = {
        'lt': 'L2',
        'rt': 'R2',
        'lb': 'L1',
        'rb': 'R1',
        'back': this == dualsense ? 'CREATE' : 'SHARE',
        'start': 'OPTIONS',
      }[key];
      if (text != null) return text;
    }
    if (this == ns2pro) {
      final text = const {
        'lt': 'ZL',
        'rt': 'ZR',
        'lb': 'L',
        'rb': 'R',
        'a': 'B',
        'b': 'A',
        'x': 'Y',
        'y': 'X',
        'start': '+',
        'back': '-',
      }[key];
      if (text != null) return text;
    }
    if (this == xbone && key == 'start') return 'MENU';
    if (this == xbone && key == 'back') return 'VIEW';
    return const {'ls': 'L3', 'rs': 'R3'}[key] ?? key.toUpperCase();
  }
}

class PadProfile {
  PadModel model = PadModel.xbox360;
  bool compatibility = true;
  double sensitivity = 1, deadZone = .13, rumble = .7;
  final placements = <String, Placement>{};
  Map<String, dynamic> encode() => {
    'model': model.name,
    'compatibility': compatibility,
    'sensitivity': sensitivity,
    'dead': deadZone,
    'rumble': rumble,
    'zones': placements.map((k, v) => MapEntry(k, v.encode())),
  };
  PadProfile();
  factory PadProfile.decode(Map<String, dynamic> raw) {
    final p = PadProfile();
    p.model = PadModel.values.byName(raw['model'] as String? ?? 'xbox360');
    p.compatibility = !p.model.native || raw['compatibility'] != false;
    p.sensitivity = (raw['sensitivity'] as num).clamp(.5, 2).toDouble();
    p.deadZone = (raw['dead'] as num).clamp(0, .4).toDouble();
    p.rumble = (raw['rumble'] as num).clamp(0, 1).toDouble();
    (raw['zones'] as Map<String, dynamic>).forEach((key, value) {
      p.placements[key] = Placement.decode(value as List);
    });
    return p;
  }
  PadProfile copy() => PadProfile.decode(encode());
}

class Profiles {
  static const key = 'nexus.pad.profiles.v1';
  static const storage = FlutterSecureStorage();
  final slots = List.generate(3, (_) => PadProfile());
  int active = 0;
  PadProfile get current => slots[active];

  static Future<Profiles> load() async {
    final result = Profiles();
    final raw = await storage.read(key: key);
    if (raw == null) return result;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final index = data['active'] as int;
    if (index < 0 || index >= result.slots.length) {
      throw const FormatException();
    }
    result.active = index;
    for (var i = 0; i < 3; i++) {
      result.slots[i] = PadProfile.decode(
        data['slots'][i] as Map<String, dynamic>,
      );
    }
    return result;
  }

  Future<void> save() => storage.write(
    key: key,
    value: jsonEncode({
      'active': active,
      'slots': slots.map((p) => p.encode()).toList(),
    }),
  );
}

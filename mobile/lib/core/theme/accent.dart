import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const defaultOrange = 0xff6a00;
const presets = <String, int>{
  'Orange': defaultOrange,
  'Blue': 0x439aff,
  'Yellow': 0xffd439,
  'Red': 0xff4747,
  'Green': 0x39db79,
  'Teal': 0x20d5cf,
  'Violet': 0xb38aff,
  'Pink': 0xff639e,
};

String hex(Color c) =>
    c.toARGB32().toRadixString(16).substring(2).toUpperCase();

class AccentPair {
  final Color highlight, fill;
  const AccentPair._(this.highlight, this.fill);
  static const original = AccentPair._(Color(0xffff6a00), Color(0xffb94700));

  static AccentPair? parse(String input) {
    final raw = input.trim().replaceFirst(RegExp('^#'), '');
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(raw)) return null;
    final value = int.parse(raw, radix: 16);
    if (value == 0 || value == 0xffffff) return null;
    if (value == defaultOrange) return original;
    final source = Color(0xff000000 | value);
    // Preserve the hue, lifting only colors that disappear into the panel.
    final hsl = HSLColor.fromColor(source);
    var bright = source;
    var light = hsl.lightness;
    while (bright.computeLuminance() < .23 && light < 1) {
      light = (light + .01).clamp(0, 1);
      bright = hsl.withLightness(light).toColor();
    }
    var amount = .72;
    Color shade() => Color.lerp(Colors.black, bright, amount)!;
    while (shade().computeLuminance() > .115) {
      amount -= .015;
    }
    return AccentPair._(bright, shade());
  }
}

class AccentPreference extends ValueNotifier<AccentPair> {
  AccentPreference() : super(AccentPair.original);
  static const _storage = FlutterSecureStorage();
  static const _key = 'nexus.accent.v1';
  int _revision = 0;

  Future<void> load() async {
    final revision = _revision;
    try {
      final raw = await _storage.read(key: _key);
      if (revision == _revision) {
        value = AccentPair.parse(raw ?? '') ?? AccentPair.original;
      }
    } catch (_) {
      // An unavailable preference must never prevent pairing.
    }
  }

  Future<void> save(AccentPair pair) async {
    _revision++;
    await _storage.write(key: _key, value: hex(pair.highlight));
    value = pair;
  }
}

final accentPreference = AccentPreference();

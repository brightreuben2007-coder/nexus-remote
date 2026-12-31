import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/network/link.dart';
import '../../core/theme/accent.dart';

enum Phase { unpaired, connecting, connected, lost }

class Session extends ChangeNotifier {
  Session() {
    accentPreference.addListener(syncAccent);
  }

  void syncAccent() {
    final link = _link;
    if (phase == Phase.connected && link != null && link.supportsAccent) {
      unawaited(
        link.command('appearance.accent', {
          'rgb': hex(accentPreference.value.highlight),
        }),
      );
    }
  }

  static const _key = 'nexus.remote.v1';
  static const _storage = FlutterSecureStorage();
  Endpoint? _saved;
  Link? _link;
  Timer? _timer;
  int _generation = 0;
  int _attempts = 0;
  Phase phase = Phase.unpaired;
  String pc = '';
  String device = '';
  String? error;
  int? latency;
  double? get jitter => _link?.timing.jitter;
  double? get meanLatency => _link?.timing.average;
  void Function(int, int)? onRumble;
  Link? get fileLink =>
      phase == Phase.connected && _link?.files == true ? _link : null;
  Link? get viewerLink =>
      phase == Phase.connected && _link?.viewer == true ? _link : null;
  bool get paired => _saved != null;
  Future<Map<String, dynamic>?> apps(
    String action, [
    Map<String, dynamic> payload = const {},
  ]) async {
    final link = _link;
    if (phase != Phase.connected || link == null) return null;
    return link.command('apps.$action', payload);
  }

  String? get connectedHost => phase == Phase.connected ? _link?.host : null;
  Future<Map<String, dynamic>?> system(
    String action, [
    Map<String, dynamic> payload = const {},
  ]) async {
    final link = _link;
    if (phase != Phase.connected || link == null) return null;
    return link.command('system.$action', payload);
  }

  Future<Map<String, dynamic>?> media(
    String action, [
    Map<String, dynamic> payload = const {},
  ]) async {
    final link = _link;
    if (phase != Phase.connected || link == null) return null;
    return link.command('media.$action', payload);
  }

  Future<bool> keyboard(Map<String, dynamic> payload) async {
    final link = _link;
    if (phase != Phase.connected || link == null) return false;
    return link.keyboard(payload);
  }

  void sendMouse(Map<String, dynamic> event) {
    if (phase == Phase.connected) _link?.mouse(event);
  }

  void sendPad(Map<String, dynamic> state) {
    if (phase == Phase.connected) _link?.gamepad(state);
  }

  Future<void> restore() async {
    final id = _generation;
    try {
      final value = await _storage.read(key: _key);
      if (id == _generation && value != null) {
        _saved = Endpoint.parse(value, saved: true);
        unawaited(connect(_saved!));
      }
    } catch (_) {
      if (id == _generation) fail('STORAGE');
    }
  }

  void scan(String raw) {
    if (phase == Phase.connecting || paired) return;
    try {
      connect(Endpoint.parse(raw));
    } on LinkError catch (e) {
      fail(e.reason);
    }
  }

  void retry() {
    if (_saved != null) connect(_saved!);
  }

  void stop() {
    _generation++;
    _timer?.cancel();
    _link?.close();
    _link = null;
    latency = null;
  }

  Future<void> connect(Endpoint endpoint) async {
    stop();
    final id = _generation;
    phase = Phase.connecting;
    error = null;
    notifyListeners();
    try {
      final link = await Link.open(endpoint);
      if (id != _generation) {
        link.close();
        return;
      }
      _link = link;
      link.onRumble = (large, small) {
        if (id == _generation) onRumble?.call(large, small);
      };
      final updated = endpoint.withTail(link.tail);
      if (!endpoint.saved || updated != endpoint) {
        final data = updated.store(link.token);
        try {
          await _storage.write(key: _key, value: data);
        } catch (_) {
          throw const LinkError('STORAGE');
        }
        if (id != _generation) return;
        _saved = Endpoint.parse(data, saved: true);
      }
      pc = link.pc;
      device = link.device;
      while (id == _generation) {
        final ms = await link.ping();
        if (id != _generation) return;
        latency = ms;
        _attempts = 0;
        final first = phase != Phase.connected;
        phase = Phase.connected;
        if (first) syncAccent();
        notifyListeners();
        await Future<void>.delayed(const Duration(seconds: 2));
      }
    } catch (e) {
      if (id != _generation) return;
      final reason = e is LinkError ? e.reason : 'OFFLINE';
      if (['UNAUTHORIZED', 'REVOKED', 'PIN'].contains(reason) && paired) {
        await forget(reason);
      } else {
        fail(reason);
      }
    }
  }

  Future<void> forget([String? reason]) async {
    stop();
    final id = _generation;
    _saved = null;
    try {
      await _storage.delete(key: _key);
    } catch (_) {
      reason = 'STORAGE';
    }
    if (id == _generation) fail(reason);
  }

  void fail(String? why) {
    stop();
    error = why;
    phase = paired ? Phase.lost : Phase.unpaired;
    if (paired) {
      _timer = Timer(
        Duration(seconds: min(30, 1 << min(5, _attempts++))),
        retry,
      );
    }
    notifyListeners();
  }

  @override
  void dispose() {
    accentPreference.removeListener(syncAccent);
    stop();
    super.dispose();
  }
}

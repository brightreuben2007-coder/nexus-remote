import 'dart:convert';
import 'dart:io';

import 'package:nexus_remote/core/network/link.dart';

Future<void> main() async {
  final input = jsonDecode(stdin.readLineSync()!) as Map<String, dynamic>;
  final pin = input['pin'] as String;
  final port = input['port'] as int;
  final code = input['code'] as String;
  Endpoint endpoint(
    String fingerprint,
    String credential, {
    bool saved = false,
  }) => Endpoint(['127.0.0.1'], port, fingerprint, credential, saved: saved);
  Future<void> reject(Endpoint ep, String reason) async {
    try {
      final unexpected = await Link.open(ep);
      unexpected.close();
      throw StateError('Accepted invalid credentials');
    } on LinkError catch (e) {
      if (e.reason != reason) {
        throw StateError('Unexpected rejection: ${e.reason}');
      }
    }
  }

  await reject(endpoint('0' * 64, code), 'PIN');
  final first = await Link.open(endpoint(pin, code));
  await first.ping();
  final token = first.token;
  first.close();
  await reject(endpoint(pin, 'a' * 43, saved: true), 'UNAUTHORIZED');
  final second = await Link.open(endpoint(pin, token, saved: true));
  await second.ping();
  if (input['measure'] == true) {
    final metrics = await second.command('system.status', {});
    if (metrics == null || metrics['cpu'] is! int || metrics['disk'] is! int) {
      throw StateError('Missing system readings');
    }
    final status = await second.command('media.status', {});
    if (status == null ||
        !status.containsKey('volume') ||
        !status.containsKey('playing')) {
      throw StateError('Missing media status');
    }
    if (!await second.keyboard({'text': 'é😀'}) ||
        await second.keyboard({
          'key': 'tab',
          'modifiers': ['alt'],
        })) {
      throw StateError('Incorrect keyboard acknowledgment');
    }
    second.mouse({'op': 'down'});
    for (var i = 0; i < 50; i++) {
      second.mouse({'op': 'move', 'dx': 1, 'dy': -2});
    }
    second.mouse({'op': 'up'});
    await second.ping();
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await second.ping();
    }
    stdout.writeln(
      '30 loopback samples: mean RTT ${second.timing.average!.toStringAsFixed(2)} ms, jitter ${second.timing.jitter!.toStringAsFixed(2)} ms',
    );
  }
  if (input['gamepad'] == true) {
    final state = <String, dynamic>{
      'lx': 0,
      'ly': 0,
      'rx': 0,
      'ry': 0,
      'lt': 0,
      'rt': 0,
      'buttons': <String>[],
    };
    second.gamepad(state);
    await second.ping();
    await Future<void>.delayed(const Duration(milliseconds: 700));
    stdout.writeln('attached');
    state.addAll({
      'lx': 1,
      'ry': -1,
      'rt': .5,
      'buttons': ['a'],
    });
    second.gamepad(state);
    await second.ping();
    stdout.writeln('held');
    await Future<void>.delayed(const Duration(milliseconds: 650));
    second.gamepad(state);
    await second.ping();
  }
  second.close();
  stdout.writeln('PASS: pin, pair, ping, token denial and reconnect');
}

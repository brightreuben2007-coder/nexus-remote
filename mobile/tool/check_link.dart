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
  second.close();
  stdout.writeln('PASS: pin, pair, ping, token denial and reconnect');
}

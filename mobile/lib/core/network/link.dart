import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

class LinkError implements Exception {
  final String reason;
  const LinkError(this.reason);
}

class Endpoint {
  final List<String> ips;
  final int port;
  final String pin;
  final String credential;
  final bool saved;

  Endpoint(
    this.ips,
    this.port,
    this.pin,
    this.credential, {
    this.saved = false,
  });

  static bool local(String ip) {
    final address = InternetAddress.tryParse(ip);
    if (address == null ||
        address.type != InternetAddressType.IPv4 ||
        address.address != ip) {
      return false;
    }
    final b = address.rawAddress;
    return b[0] == 10 ||
        (b[0] == 192 && b[1] == 168) ||
        (b[0] == 172 && b[1] >= 16 && b[1] <= 31);
  }

  factory Endpoint.parse(String text, {bool saved = false}) {
    const invalid = LinkError('INVALID');
    try {
      if (text.length > 2048) throw invalid;
      final map = jsonDecode(text) as Map<String, dynamic>;
      final ips = List<String>.from(map['ips'] as List);
      final port = map['port'] as int;
      final pin = map['pin'] as String;
      final secret = map[saved ? 'token' : 'code'] as String;
      if (map.length != 4 ||
          ips.isEmpty ||
          ips.length > 16 ||
          !ips.every(local) ||
          port < 1 ||
          port > 65535 ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(pin) ||
          !(saved ? RegExp(r'^[A-Za-z0-9_-]{43}$') : RegExp(r'^[a-f0-9]{16}$'))
              .hasMatch(secret)) {
        throw invalid;
      }
      return Endpoint(ips, port, pin, secret, saved: saved);
    } catch (_) {
      throw invalid;
    }
  }

  String store(String token) =>
      jsonEncode({'ips': ips, 'port': port, 'pin': pin, 'token': token});
}

class Link {
  final WebSocket socket;
  final StreamIterator<dynamic> messages;
  final HttpClient client;
  late String pc;
  late String device;
  late String token;
  int _seq = 0;

  void gamepad(Map<String, dynamic> snapshot) {
    if (socket.readyState != WebSocket.open) return;
    socket.add(
      jsonEncode({
        'v': 1,
        'type': 'gamepad',
        'seq': _seq++,
        'payload': snapshot,
      }),
    );
  }

  Link._(this.socket, this.client) : messages = StreamIterator(socket);

  static Future<Link> open(Endpoint endpoint) async {
    for (final host in endpoint.ips) {
      var mismatch = false;
      final client =
          HttpClient(context: SecurityContext(withTrustedRoots: false))
            ..findProxy = ((_) => 'DIRECT')
            ..connectionTimeout = const Duration(seconds: 4)
            ..badCertificateCallback = (cert, h, p) {
              mismatch =
                  h != host ||
                  p != endpoint.port ||
                  sha256.convert(cert.der).toString() != endpoint.pin;
              return !mismatch;
            };
      Link? link;
      try {
        final socket = await WebSocket.connect(
          'wss://$host:${endpoint.port}/',
          customClient: client,
        ).timeout(const Duration(seconds: 6));
        link = Link._(socket, client);
        final reply = await link.request(endpoint.saved ? 'auth' : 'pair', {
          if (endpoint.saved)
            'token': endpoint.credential
          else
            'code': endpoint.credential,
        }, 'ready');
        link.pc = reply['pc'] as String;
        link.device = reply['device'] as String;
        link.token = endpoint.saved
            ? endpoint.credential
            : reply['token'] as String;
        if (reply.length != (endpoint.saved ? 2 : 3) ||
            link.pc.isEmpty ||
            link.pc.length > 255 ||
            !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(link.token)) {
          throw const LinkError('INVALID');
        }
        return link;
      } catch (e) {
        link?.close();
        client.close(force: true);
        if (mismatch) throw const LinkError('PIN');
        if (e is LinkError && e.reason != 'OFFLINE') rethrow;
      }
    }
    throw const LinkError('OFFLINE');
  }

  Future<Map<String, dynamic>> request(
    String type,
    Map<String, String> payload,
    String expected,
  ) async {
    socket.add(jsonEncode({'v': 1, 'type': type, 'payload': payload}));
    if (!await messages.moveNext().timeout(const Duration(seconds: 5))) {
      throw LinkError(socket.closeReason ?? 'OFFLINE');
    }
    final raw = messages.current;
    if (raw is! String || utf8.encode(raw).length > 8192) {
      throw const LinkError('INVALID');
    }
    final msg = jsonDecode(raw) as Map<String, dynamic>;
    if (msg.length != 3 ||
        msg['v'] is! int ||
        msg['v'] != 1 ||
        msg['type'] != expected) {
      throw const LinkError('INVALID');
    }
    return msg['payload'] as Map<String, dynamic>;
  }

  Future<int> ping() async {
    final clock = Stopwatch()..start();
    if ((await request('ping', {}, 'pong')).isNotEmpty) {
      throw const LinkError('INVALID');
    }
    return clock.elapsedMilliseconds;
  }

  void close() {
    unawaited(messages.cancel());
    unawaited(socket.close());
    client.close(force: true);
  }
}

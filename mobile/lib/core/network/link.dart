import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'timing.dart';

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

  static bool tailscale(String ip) {
    final addr = InternetAddress.tryParse(ip);
    if (addr == null ||
        addr.type != InternetAddressType.IPv4 ||
        addr.address != ip ||
        ip == '100.100.100.100') {
      return false;
    }
    final b = addr.rawAddress;
    return b[0] == 100 && b[1] >= 64 && b[1] < 128;
  }

  Endpoint withTail(String? tail) {
    if (tail == null || !tailscale(tail)) return this;
    final routes = [...ips.where((ip) => !tailscale(ip)).take(15), tail];
    if (routes.join(',') == ips.join(',')) return this;
    return Endpoint(routes, port, pin, credential, saved: saved);
  }

  static bool local(String ip) {
    final address = InternetAddress.tryParse(ip);
    if (address == null ||
        address.type != InternetAddressType.IPv4 ||
        address.address != ip) {
      return false;
    }
    final b = address.rawAddress;
    return tailscale(ip) ||
        b[0] == 10 ||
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
  late final StreamSubscription<dynamic> messages;
  final timing = Timing();
  void Function(int, int)? onRumble;
  Completer<Map<String, dynamic>>? _reply;
  String? _expected;
  LinkError? _failure;
  final _outbox = <Map<String, dynamic>>[];
  Future<void>? _writing;
  final HttpClient client;
  String? tail;
  late String pc;
  late String device;
  late String token;
  int _seq = 0;
  int _requestId = 0;
  final _commands = <String, Completer<Map<String, dynamic>?>>{};

  Future<bool> keyboard(Map<String, dynamic> payload) async {
    return await command(
          payload.containsKey('text') ? 'keyboard.text' : 'keyboard.key',
          payload,
        ) !=
        null;
  }

  Future<Map<String, dynamic>?> command(
    String action,
    Map<String, dynamic> payload,
  ) async {
    if (_failure != null ||
        socket.readyState != WebSocket.open ||
        _outbox.length >= 16 ||
        _commands.length >= 16) {
      return null;
    }
    final id = (++_requestId).toString();
    if (action == 'screen.start') _offerId = id;
    final reply = Completer<Map<String, dynamic>?>();
    _commands[id] = reply;
    _outbox.add({
      'v': 1,
      'type': 'command',
      'request_id': id,
      'action': action,
      'payload': payload,
    });
    _writing ??= _drain();
    try {
      return await reply.future.timeout(
        Duration(seconds: action == 'screen.start' ? 11 : 5),
      );
    } on TimeoutException {
      _fail('OFFLINE');
      return null;
    } finally {
      if (_offerId == id) _offerId = null;
      _commands.remove(id);
    }
  }

  bool supportsAccent = false;
  bool viewer = false;
  bool files = false;
  String? _offerId;

  void gamepad(Map<String, dynamic> snapshot) {
    _enqueue('gamepad', snapshot);
  }

  void mouse(Map<String, dynamic> event) {
    _enqueue('mouse', event);
  }

  void _enqueue(String type, Map<String, dynamic> payload) {
    if (socket.readyState != WebSocket.open) return;
    if (_failure != null) return;
    if (_outbox.isNotEmpty && _outbox.last['type'] == type) {
      final previous = _outbox.last['payload'] as Map<String, dynamic>;
      final op = payload['op'];
      if (type == 'gamepad') {
        _outbox.removeLast();
      } else if (previous['op'] == op &&
          (op == 'move' || op == 'scroll' || op == 'hold')) {
        final limit = op == 'scroll' ? 16 : 4096;
        for (final key in ['dx', 'dy']) {
          if (payload.containsKey(key)) {
            previous[key] = ((previous[key] as int) + (payload[key] as int))
                .clamp(-limit, limit);
          }
        }
        return;
      }
    }
    if (_outbox.length >= 16) {
      _fail('OFFLINE');
      unawaited(socket.close());
      return;
    }
    _outbox.add({
      'v': 1,
      'type': type,
      'seq': _seq++,
      'payload': Map<String, dynamic>.of(payload),
    });
    _writing ??= _drain();
  }

  Future<void> _drain() async {
    try {
      while (_outbox.isNotEmpty && _failure == null) {
        final next = jsonEncode(_outbox.removeAt(0));
        await socket.addStream(Stream.value(next));
      }
    } catch (_) {
      _fail('OFFLINE');
    } finally {
      _writing = null;
    }
  }

  final String host;
  Link._(this.socket, this.client, this.host) {
    messages = socket.listen(
      _receive,
      onError: (Object error) => _fail('OFFLINE'),
      onDone: () => _fail(socket.closeReason ?? 'OFFLINE'),
    );
  }

  void _fail(String reason) {
    _failure ??= LinkError(reason);
    _outbox.clear();
    for (final command in _commands.values) {
      if (!command.isCompleted) command.complete(null);
    }
    final pending = _reply;
    if (pending != null && !pending.isCompleted) {
      pending.completeError(_failure!);
    }
    onRumble?.call(0, 0);
  }

  void _receive(dynamic raw) {
    try {
      if (raw is! String || utf8.encode(raw).length > 65536) {
        throw const FormatException();
      }
      final msg = jsonDecode(raw) as Map<String, dynamic>;
      final offer =
          msg['type'] == 'screen.offer' &&
          _offerId != null &&
          msg['request_id'] == _offerId;
      if (!offer && utf8.encode(raw).length > 8192) {
        throw const FormatException();
      }
      if ((msg['type'] == 'response' || offer) &&
          msg['v'] is int &&
          msg['v'] == 1) {
        final reply = _commands[msg['request_id']];
        final success = msg['success'] as bool;
        if (reply == null ||
            reply.isCompleted ||
            msg.length != (success && !msg.containsKey('payload') ? 4 : 5) ||
            (!success && msg['error']?['code'] != 'INPUT_BLOCKED')) {
          throw const FormatException();
        }
        reply.complete(
          success
              ? (msg['payload'] ?? <String, dynamic>{}) as Map<String, dynamic>
              : null,
        );
        return;
      }
      if (msg.length != 3 || msg['v'] is! int || msg['v'] != 1) {
        throw const FormatException();
      }
      final data = msg['payload'] as Map<String, dynamic>;
      if (msg['type'] == 'rumble' && _expected != 'ready') {
        final large = data['large'] as int, small = data['small'] as int;
        if (data.length != 2 ||
            large < 0 ||
            large > 255 ||
            small < 0 ||
            small > 255) {
          throw const FormatException();
        }
        onRumble?.call(large, small);
        return;
      }
      if (_reply == null || _reply!.isCompleted || _expected != msg['type']) {
        throw const FormatException();
      }
      _reply!.complete(data);
    } catch (_) {
      _fail('INVALID');
      unawaited(socket.close(1008));
    }
  }

  static bool readySupportsAccent(
    Map<String, dynamic> reply, {
    required bool saved,
  }) {
    final expected = {'pc', 'device', if (!saved) 'token'};
    if (reply.containsKey('files')) {
      if (reply['files'] != true) throw const LinkError('INVALID');
      expected.add('files');
    }
    if (reply.containsKey('viewer')) {
      if (reply['viewer'] is! bool) throw const LinkError('INVALID');
      expected.add('viewer');
    }
    if (reply.containsKey('tailscale')) {
      final route = reply['tailscale'];
      if (route is! String || !Endpoint.tailscale(route)) {
        throw const LinkError('INVALID');
      }
      expected.add('tailscale');
    }
    if (reply.containsKey('accent')) {
      if (reply['accent'] is! bool) throw const LinkError('INVALID');
      expected.add('accent');
    }
    if (reply.length != expected.length ||
        !expected.every(reply.containsKey) ||
        reply['pc'] is! String ||
        reply['device'] is! String ||
        (!saved && reply['token'] is! String)) {
      throw const LinkError('INVALID');
    }
    return reply['accent'] == true;
  }

  static Future<Link> open(Endpoint endpoint) async {
    var pinMismatch = false;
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
          headers: const {
            'X-Nexus-Routes': '1',
            'X-Nexus-Viewer': '1',
            'X-Nexus-Files': '1',
          },
          customClient: client,
        ).timeout(const Duration(seconds: 6));
        link = Link._(socket, client, host);
        final reply = await link.request(endpoint.saved ? 'auth' : 'pair', {
          if (endpoint.saved)
            'token': endpoint.credential
          else
            'code': endpoint.credential,
        }, 'ready');
        link.supportsAccent = readySupportsAccent(reply, saved: endpoint.saved);
        link.viewer = reply['viewer'] == true;
        link.files = reply['files'] == true;
        link.tail = reply['tailscale'] as String?;
        link.pc = reply['pc'] as String;
        link.device = reply['device'] as String;
        link.token = endpoint.saved
            ? endpoint.credential
            : reply['token'] as String;
        if (link.pc.isEmpty ||
            link.pc.length > 255 ||
            !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(link.token)) {
          throw const LinkError('INVALID');
        }
        return link;
      } catch (e) {
        link?.close();
        client.close(force: true);
        if (mismatch) {
          pinMismatch = true;
          continue;
        }
        if (e is LinkError && e.reason != 'OFFLINE') rethrow;
      }
    }
    if (pinMismatch) throw const LinkError('PIN');
    throw const LinkError('OFFLINE');
  }

  Future<Map<String, dynamic>> request(
    String type,
    Map<String, String> payload,
    String expected,
  ) async {
    if (_writing != null) await _writing!.timeout(const Duration(seconds: 5));
    if (_failure != null) throw _failure!;
    if (_reply != null) throw StateError('Request already pending');
    final pending = Completer<Map<String, dynamic>>();
    _reply = pending;
    _expected = expected;
    try {
      socket.add(jsonEncode({'v': 1, 'type': type, 'payload': payload}));
      return await pending.future.timeout(const Duration(seconds: 5));
    } finally {
      _reply = null;
      _expected = null;
    }
  }

  Future<int> ping() async {
    final clock = Stopwatch()..start();
    if ((await request('ping', {}, 'pong')).isNotEmpty) {
      throw const LinkError('INVALID');
    }
    timing.add(clock.elapsedMicroseconds);
    return clock.elapsedMilliseconds;
  }

  void close() {
    _fail('OFFLINE');
    onRumble = null;
    unawaited(messages.cancel());
    unawaited(socket.close());
    client.close(force: true);
  }
}

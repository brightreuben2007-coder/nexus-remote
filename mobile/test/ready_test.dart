import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_remote/core/network/link.dart';

void main() {
  test('Tail address range and route replacement', () {
    for (final bad in [
      '100.63.255.255',
      '100.128.0.0',
      '100.100.100.100',
      '100.65.2.3/path',
      '8.8.8.8',
    ]) {
      expect(Endpoint.local(bad), isFalse);
    }
    final original = Endpoint(
      ['192.168.1.5', '100.64.0.1'],
      48761,
      'a' * 64,
      'b' * 43,
      saved: true,
    );
    final updated = original.withTail('100.127.255.254');
    expect(updated.ips, ['192.168.1.5', '100.127.255.254']);
    expect(updated.withTail('100.127.255.254'), same(updated));
    expect(
      Endpoint.parse(updated.store(updated.credential), saved: true).ips,
      updated.ips,
    );
  });
  for (final saved in [true, false]) {
    test('Validate ready with and without accent support, saved=$saved', () {
      final reply = <String, dynamic>{
        'pc': 'Test',
        'device': 'Android',
        if (!saved) 'token': 'a' * 43,
      };
      bool check(Map<String, dynamic> data) =>
          Link.readySupportsAccent(data, saved: saved);
      expect(check(reply), isFalse);
      expect(check({...reply, 'viewer': true, 'accent': true}), isTrue);
      expect(
        () => check({...reply, 'viewer': 'true'}),
        throwsA(isA<LinkError>()),
      );
      expect(
        check({...reply, 'tailscale': '100.64.1.2', 'accent': true}),
        isTrue,
      );
      expect(
        () => check({...reply, 'tailscale': '8.8.8.8'}),
        throwsA(isA<LinkError>()),
      );
      expect(check({...reply, 'accent': true}), isTrue);
      expect(check({...reply, 'accent': false}), isFalse);
      for (final invalid in [
        {...reply, 'accent': 1},
        {...reply, 'unknown': true},
        {...reply, 'accent': true}..remove('device'),
        if (saved)
          {...reply, 'token': 'a' * 43}
        else
          {...reply}..remove('token'),
      ]) {
        expect(() => check(invalid), throwsA(isA<LinkError>()));
      }
    });
  }
}

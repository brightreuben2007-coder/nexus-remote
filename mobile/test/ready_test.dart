import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_remote/core/network/link.dart';

void main() {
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

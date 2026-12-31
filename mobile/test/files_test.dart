import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_remote/features/files/files.dart';

void main() {
  test('only simple display names travel over the connection', () {
    for (final name in [
      '',
      '../x',
      'CON',
      'AUX.txt',
      r'a\b',
      'C:abc',
      'x.',
      ' x',
      'a\u202etxt',
    ]) {
      expect(safeFilename(name), isFalse, reason: name);
    }
    expect(safeFilename('Nexus photo 01.png'), isTrue);
    expect(safeFilename('旅行.jpg'), isTrue);
    expect(4 * ((blockSize + 2) ~/ 3) + 200, lessThan(8192));
  });
}

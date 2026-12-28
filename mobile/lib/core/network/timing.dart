class Timing {
  final _samples = <int>[];
  void add(int micros) {
    _samples.add(micros);
    if (_samples.length > 30) _samples.removeAt(0);
  }

  void clear() => _samples.clear();
  int get count => _samples.length;
  double? get average =>
      count == 0 ? null : _samples.reduce((a, b) => a + b) / count / 1000;
  double? get jitter {
    if (count < 2) return null;
    var sum = 0;
    for (var i = 1; i < count; i++) {
      sum += (_samples[i] - _samples[i - 1]).abs();
    }
    return sum / (count - 1) / 1000;
  }
}

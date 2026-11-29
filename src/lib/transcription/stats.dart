double median(List<double> values) {
  final s = [...values]..sort();
  final n = s.length;
  if (n == 0) return double.nan;
  return n.isOdd ? s[(n - 1) ~/ 2] : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2;
}

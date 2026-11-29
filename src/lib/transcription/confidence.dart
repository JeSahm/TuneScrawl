import 'quantizer.dart';

/// How sure TuneScrawl is of a whole take, in words people can act on.
enum Sureness { sure, mostlySure, unsure }

/// Story 6: confidence in a score, per bar and as a whole, built from each
/// note's [ScoreEvent.confidence].
class Confidence {
  /// A bar with any note below this is flagged to check.
  static const double doubtful = 0.6;

  /// Below this on average, the take is refused rather than shown.
  static const double minOverall = 0.45;

  /// Lowest note confidence in each bar; 1 for a bar of rests.
  static List<double> perBar(Score s) {
    final bars = List<double>.filled((s.totalUnits / Quantizer.bar).ceil(), 1);
    for (final e in s.events) {
      final b = e.at ~/ Quantizer.bar;
      if (e.isNote && e.confidence < bars[b]) bars[b] = e.confidence;
    }
    return bars;
  }

  /// Bars to check, counting from 0.
  static List<int> doubtfulBars(Score s) {
    final bars = perBar(s);
    return [
      for (var b = 0; b < bars.length; b++)
        if (bars[b] < doubtful) b,
    ];
  }

  /// Mean confidence of the heard notes (tied pieces counted once).
  static double overall(Score s) {
    var sum = 0.0, n = 0;
    for (var i = 0; i < s.events.length; i++) {
      final e = s.events[i];
      if (!e.isNote || (i > 0 && s.events[i - 1].tie)) continue;
      sum += e.confidence;
      n++;
    }
    return n == 0 ? 1 : sum / n;
  }

  static Sureness sureness(Score s) {
    final doubt = doubtfulBars(s).length;
    final bars = perBar(s).length;
    if (doubt == 0) return Sureness.sure;
    if (doubt * 2 > bars || overall(s) < 0.7) return Sureness.unsure;
    return Sureness.mostlySure;
  }
}

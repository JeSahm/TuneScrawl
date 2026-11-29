import 'dart:math' as math;

import 'quantizer.dart';

/// The key a melody is in: the note it feels at home on, and whether it
/// sounds major or minor.
class MusicKey {
  const MusicKey(this.tonic, {required this.major});

  /// Pitch class of the home note, 0 = C.
  final int tonic;
  final bool major;

  static const _names = ['C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'];

  String get tonicName => _names[tonic];
  String get mode => major ? 'major' : 'minor';

  @override
  String toString() => '$tonicName $mode';
}

/// Finds the key of a score by the Krumhansl–Kessler method: how long each
/// pitch class sounds, compared against how strongly each one belongs to
/// every major and minor key. It names the key a listener would hear; the
/// notation itself is still written without a key signature.
class KeyFinder {
  static const _major = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88];
  static const _minor = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17];

  /// Null for a score with no notes.
  static MusicKey? of(Score s) {
    final weight = List<double>.filled(12, 0);
    for (final e in s.events) {
      if (e.isNote) weight[e.midi! % 12] += e.units;
    }
    if (weight.every((w) => w == 0)) return null;

    MusicKey? best;
    var bestR = double.negativeInfinity;
    for (var tonic = 0; tonic < 12; tonic++) {
      for (final major in [true, false]) {
        final profile = major ? _major : _minor;
        final r = _correlation(weight, [for (var pc = 0; pc < 12; pc++) profile[(pc - tonic) % 12]]);
        if (r > bestR) {
          bestR = r;
          best = MusicKey(tonic, major: major);
        }
      }
    }
    return best;
  }

  static double _correlation(List<double> a, List<double> b) {
    final ma = a.reduce((x, y) => x + y) / a.length, mb = b.reduce((x, y) => x + y) / b.length;
    var num = 0.0, da = 0.0, db = 0.0;
    for (var i = 0; i < a.length; i++) {
      num += (a[i] - ma) * (b[i] - mb);
      da += (a[i] - ma) * (a[i] - ma);
      db += (b[i] - mb) * (b[i] - mb);
    }
    return da == 0 || db == 0 ? 0 : num / math.sqrt(da * db);
  }
}

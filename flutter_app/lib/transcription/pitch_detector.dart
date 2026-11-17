import 'dart:math' as math;
import 'dart:typed_data';

/// Result of analysing one window.
class PitchReading {
  const PitchReading(this.frequency, this.rms, this.clarity);

  /// Hz, or -1 when no pitch was found.
  final double frequency;
  final double rms;
  final double clarity;

  bool get voiced => frequency > 0;
}

/// Monophonic pitch detection (YIN). Works the same for humming, singing and
/// single-note instruments, so the caller never says which one it is.
/// Ported from app/js/pitch.js.
class PitchDetector {
  static const int window = 1024;
  static const int bufferSize = 2048;
  static const double minHz = 65; // C2, low male hum
  static const double maxHz = 1100; // C6, whistling and high instruments
  static const double silenceRms = 0.012;
  static const double threshold = 0.15;

  PitchReading detect(Float32List buf, double sampleRate) {
    final n = buf.length;
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      sum += buf[i] * buf[i];
    }
    final rms = math.sqrt(sum / n);
    if (rms < silenceRms) return PitchReading(-1, rms, 0);

    final minLag = (sampleRate / maxHz).floor();
    final maxLag = math.min((sampleRate / minHz).floor(), n - window - 2);
    if (maxLag <= minLag) return PitchReading(-1, rms, 0);

    // Difference function, then cumulative mean normalised difference.
    final cmnd = Float64List(maxLag + 2);
    cmnd[0] = 1;
    var running = 0.0;
    var filled = 0;

    /// Fills [cmnd] up to and including [lag]. Each lag needs the running
    /// sum of every lag before it, so they are filled strictly in order.
    void fillTo(int lag) {
      for (; filled < lag; filled++) {
        final l = filled + 1;
        var s = 0.0;
        for (var j = 0; j < window; j++) {
          final x = buf[j] - buf[j + l];
          s += x * x;
        }
        running += s;
        cmnd[l] = running > 0 ? (s * l) / running : 1;
      }
    }

    // The first dip below [threshold] is the period, so lags are only
    // computed as far as needed: up to the bottom of that dip, plus one for
    // the interpolation below. For a mid-range note that's a fraction of
    // them; the result is identical to computing them all.
    var tau = -1;
    for (var lag = minLag; lag <= maxLag; lag++) {
      fillTo(lag + 1);
      if (cmnd[lag] < threshold) {
        while (lag + 1 <= maxLag && cmnd[lag + 1] < cmnd[lag]) {
          lag++;
          fillTo(lag + 1);
        }
        tau = lag;
        break;
      }
    }
    if (tau < 1) return PitchReading(-1, rms, 0);

    final a = cmnd[tau - 1], b = cmnd[tau], c = cmnd[tau + 1];
    final den = a + c - 2 * b;
    final shift = den != 0 ? (a - c) / (2 * den) : 0.0;
    final freq = sampleRate / (tau + shift);

    // Several notes at once repeat together at a low "phantom" pitch that
    // nobody played. A real note has energy in its first few harmonics; a
    // phantom has almost none there, so it is not a clear single pitch.
    if (harmonicFocus(buf, sampleRate, freq) < minHarmonicFocus) {
      return PitchReading(-1, rms, 0);
    }
    return PitchReading(freq, rms, (1 - b).clamp(0, 1).toDouble());
  }

  /// Share of the energy in harmonics 1 to 8 that sits in harmonics 1 to 3.
  static const double minHarmonicFocus = 0.2;

  static double harmonicFocus(Float32List buf, double sampleRate, double f0) {
    var low = 0.0, total = 0.0;
    for (var k = 1; k <= 8 && k * f0 < sampleRate / 2; k++) {
      final e = _goertzel(buf, sampleRate, k * f0);
      total += e;
      if (k <= 3) low += e;
    }
    return total > 0 ? low / total : 0;
  }

  /// Energy of [buf] at one frequency.
  static double _goertzel(Float32List buf, double sampleRate, double freq) {
    final w = 2 * math.pi * freq / sampleRate;
    final coeff = 2 * math.cos(w);
    var s1 = 0.0, s2 = 0.0;
    for (var i = 0; i < buf.length; i++) {
      final s0 = buf[i] + coeff * s1 - s2;
      s2 = s1;
      s1 = s0;
    }
    return s1 * s1 + s2 * s2 - coeff * s1 * s2;
  }

  static double toMidi(double frequency) =>
      69 + 12 * math.log(frequency / 440) / math.ln2;
}

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/transcription/pitch_detector.dart';

Float32List tone(double hz, {double sr = 48000, int harmonics = 3}) {
  final buf = Float32List(PitchDetector.bufferSize);
  for (var i = 0; i < buf.length; i++) {
    var s = 0.0;
    for (var k = 1; k <= harmonics; k++) {
      s += math.sin(2 * math.pi * hz * k * i / sr) / k;
    }
    buf[i] = 0.3 * s;
  }
  return buf;
}

double cents(double a, double b) => 1200 * math.log(a / b) / math.ln2;

void main() {
  final detector = PitchDetector();

  for (final hz in [82.4, 110.0, 196.0, 261.6, 440.0, 659.3, 987.8]) {
    test('detects $hz Hz within 10 cents', () {
      for (final sr in [44100.0, 48000.0]) {
        final r = detector.detect(tone(hz, sr: sr), sr);
        expect(r.voiced, isTrue, reason: '$hz Hz at $sr');
        expect(cents(r.frequency, hz).abs(), lessThan(10), reason: '$hz Hz at $sr');
        expect(r.clarity, greaterThan(0.85));
      }
    });
  }

  test('a chord does not report its low phantom pitch as a note', () {
    // C4 + E4 + G4 repeat together at C2. Nobody played C2.
    final buf = Float32List(PitchDetector.bufferSize);
    for (final hz in [261.63, 329.63, 392.0]) {
      final t = tone(hz);
      for (var i = 0; i < buf.length; i++) {
        buf[i] += t[i] / 3;
      }
    }
    final r = detector.detect(buf, 48000);
    expect(r.voiced, isFalse, reason: 'reported ${r.frequency} Hz');
  });

  test('silence has no pitch', () {
    final r = detector.detect(Float32List(PitchDetector.bufferSize), 48000);
    expect(r.voiced, isFalse);
    expect(r.clarity, 0);
  });

  test('toMidi maps A4 to 69 and C4 to 60', () {
    expect(PitchDetector.toMidi(440), closeTo(69, 1e-9));
    expect(PitchDetector.toMidi(261.6256), closeTo(60, 1e-3));
  });
}

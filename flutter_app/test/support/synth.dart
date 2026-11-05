import 'dart:math' as math;
import 'dart:typed_data';

/// Generates test audio in code, so tests need no recordings and no network.
/// A melody is a list of (midi, beats) pairs.
typedef Melody = List<(int midi, double beats)>;

const double sampleRate = 48000;

/// "Twinkle, Twinkle" bars 1 to 4: C C G G A A G, F F E E D D C.
const Melody twinkle = [
  (60, 1), (60, 1), (67, 1), (67, 1), (69, 1), (69, 1), (67, 2),
  (65, 1), (65, 1), (64, 1), (64, 1), (62, 1), (62, 1), (60, 2),
];

double _hz(double midi) => 440 * math.pow(2, (midi - 69) / 12).toDouble();

Float32List _render(int frames, double Function(int i) sample) {
  final out = Float32List(frames);
  for (var i = 0; i < frames; i++) {
    out[i] = sample(i);
  }
  return out;
}

/// A plucked or struck instrument: exact pitch, bright harmonics, a sharp
/// attack and a decaying tail, like a piano or guitar.
Float32List instrument(Melody melody, {double bpm = 100}) {
  final beat = 60 / bpm;
  final parts = <Float32List>[];
  for (final (midi, beats) in melody) {
    final len = (beats * beat * sampleRate).round();
    final f = _hz(midi.toDouble());
    parts.add(_render(len, (i) {
      final t = i / sampleRate;
      final attack = math.min(1.0, t / 0.005);
      final release = math.min(1.0, (len - i) / (0.03 * sampleRate));
      final env = attack * release * math.exp(-1.8 * t);
      var s = 0.0;
      for (var k = 1; k <= 6; k++) {
        s += math.sin(2 * math.pi * f * k * t) / math.pow(k, 1.3);
      }
      return 0.25 * env * s;
    }));
  }
  return _join(parts);
}

/// A human voice: vibrato, slow drift, a scoop up into each note, softer
/// attacks, breath noise, and a short breath between notes.
/// [cents] sings note i that many cents away from where it should be, to
/// test notes that land between two pitches.
Float32List voice(Melody melody, {double bpm = 100, int seed = 7, Map<int, double> cents = const {}}) {
  final rnd = math.Random(seed);
  final beat = 60 / bpm;
  final parts = <Float32List>[];
  var drift = 0.0;
  for (final (n, (midi, beats)) in melody.indexed) {
    final len = (beats * beat * sampleRate).round();
    final breath = (0.06 * sampleRate).round();
    final sung = len - breath;
    final f0 = _hz(midi + (cents[n] ?? 0) / 100);
    var phase = 0.0;
    drift = (drift + (rnd.nextDouble() - 0.5) * 12).clamp(-15.0, 15.0);
    parts.add(_render(len, (i) {
      final noise = (rnd.nextDouble() * 2 - 1) * 0.012;
      if (i >= sung) return noise;
      final t = i / sampleRate;
      final scoop = t < 0.06 ? -80 * (1 - t / 0.06) : 0.0;
      final cents = 30 * math.sin(2 * math.pi * 5.5 * t) + drift + scoop;
      phase += 2 * math.pi * f0 * math.pow(2, cents / 1200) / sampleRate;
      final attack = math.min(1.0, t / 0.04);
      final release = math.min(1.0, (sung - i) / (0.04 * sampleRate));
      const formants = [1.0, 0.7, 0.45, 0.3, 0.18, 0.1];
      var s = 0.0;
      for (var k = 0; k < formants.length; k++) {
        s += formants[k] * math.sin((k + 1) * phase);
      }
      return 0.18 * attack * release * s + noise;
    }));
  }
  return _join(parts);
}

/// Several notes at once (a strummed chord), held for [seconds].
Float32List chord(List<int> midis, {double seconds = 3}) {
  final len = (seconds * sampleRate).round();
  return _render(len, (i) {
    final t = i / sampleRate;
    var s = 0.0;
    for (final m in midis) {
      final f = _hz(m.toDouble());
      for (var k = 1; k <= 4; k++) {
        s += math.sin(2 * math.pi * f * k * t) / (k * midis.length);
      }
    }
    return 0.3 * s;
  });
}

/// Broadband noise, like a fan or a busy room, with no pitch at all.
Float32List noise({double seconds = 3, double level = 0.2, int seed = 3}) {
  final rnd = math.Random(seed);
  return _render((seconds * sampleRate).round(), (_) => (rnd.nextDouble() * 2 - 1) * level);
}

/// Near-silence: a quiet room with nobody singing.
Float32List silence({double seconds = 3}) => noise(seconds: seconds, level: 0.002);

Float32List _join(List<Float32List> parts) {
  final total = parts.fold<int>(0, (s, p) => s + p.length);
  final out = Float32List(total + (0.3 * sampleRate).round());
  var at = 0;
  for (final p in parts) {
    out.setAll(at, p);
    at += p.length;
  }
  return out;
}

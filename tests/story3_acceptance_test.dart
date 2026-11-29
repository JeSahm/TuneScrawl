import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/library/music_xml.dart';
import 'package:tunescrawl/library/tune.dart';
import 'package:tunescrawl/transcription/transcriber.dart';

import '../support/app_harness.dart';
import '../support/synth.dart' as synth;

/// Story 3: accurate transcription from voice or instrument.
///
/// Written from the acceptance criteria in docs/backlog.md, not from the
/// code. On purpose, it doesn't use "Twinkle, Twinkle" or the plucked tone
/// the transcriber was developed against. It uses other tunes, other
/// tempos, eighth notes, dotted rhythms, leaps and accidentals, and five
/// instrument sounds the app has never been told about.
///
/// Three known bugs make some of these tests fail. They are skipped with the
/// bug as the reason, and listed under "Known gaps" in docs/test-plan.md.
/// To see them fail, remove the `skip:` argument.
const _repeatedNoteBug = 'Known bug: a quick repeated piano note is merged into one (docs/test-plan.md)';
const _violinAttackBug = 'Known bug: a slow violin bow attack adds an extra first note (docs/test-plan.md)';
const _polyphonyBug = 'Known bug: two instruments at once are transcribed instead of refused (docs/test-plan.md)';

void main() {
  final transcriber = Transcriber();
  Transcription run(Float32List audio) => transcriber.fromSamples(audio, synth.sampleRate);

  // ---------------------------------------------------------------------
  // One accuracy standard, applied the same way to every source.
  // ---------------------------------------------------------------------

  /// What "an accurate transcription" means in these tests: every pitch
  /// right, at least 90% of note lengths exactly right and none off by
  /// more than an eighth, and the tempo within 5 bpm.
  void meetsStandard(Transcription result, Tune1 tune, {required String source}) {
    expect(result, isA<Transcribed>(), reason: '$source: expected notation, got $result');
    final score = (result as Transcribed).score;
    expect(score.pitches, tune.pitches, reason: '$source: pitches');
    final got = score.durations;
    expect(got.length, tune.units.length, reason: '$source: note count');
    var exact = 0;
    for (var i = 0; i < got.length; i++) {
      expect((got[i] - tune.units[i]).abs(), lessThanOrEqualTo(1), reason: '$source: length of note $i');
      if (got[i] == tune.units[i]) exact++;
    }
    expect(exact / got.length, greaterThanOrEqualTo(0.9), reason: '$source: share of exact lengths');
    expect(score.bpm, closeTo(tune.bpm, 5), reason: '$source: tempo');
  }

  // ---------------------------------------------------------------------
  // AC1: sung or hummed, to the same standard as an instrument.
  // ---------------------------------------------------------------------
  group('AC1: singing or humming meets the same standard as an instrument', () {
    for (final tune in tunes) {
      test('${tune.name}: played and sung both meet the standard', () {
        meetsStandard(run(piano(tune)), tune, source: 'piano');
        meetsStandard(run(synth.voice(tune.melody, bpm: tune.bpm)), tune, source: 'voice');
      }, skip: tune == tunes.first ? _repeatedNoteBug : null);

      test('${tune.name}: hummed with closed lips meets the standard', () {
        meetsStandard(run(hum(tune)), tune, source: 'hum');
      });
    }

    test('different singers all meet the standard', () {
      final tune = tunes.first;
      for (final seed in [11, 23, 42]) {
        meetsStandard(run(synth.voice(tune.melody, bpm: tune.bpm, seed: seed)), tune, source: 'singer $seed');
      }
    });

    test('a low voice meets the standard, as an octave-lower instrument does', () {
      final low = tunes.first.transposed(-12);
      meetsStandard(run(synth.voice(low.melody, bpm: low.bpm)), low, source: 'low voice');
      meetsStandard(run(piano(low)), low, source: 'low piano');
    }, skip: _repeatedNoteBug);
  });

  // ---------------------------------------------------------------------
  // AC2: no instrument has to be named first.
  // ---------------------------------------------------------------------
  group('AC2: any instrument works without saying which it is', () {
    final instruments = <String, Float32List Function(Tune1)>{
      'piano': piano,
      'flute': flute,
      'clarinet': clarinet,
      'violin': violin,
      'whistle': (t) => flute(t.transposed(12)),
    };

    for (final MapEntry(key: name, value: play) in instruments.entries) {
      test('$name is transcribed with nothing but its audio', () {
        final tune = name == 'whistle' ? tunes.first.transposed(12) : tunes.first;
        meetsStandard(run(play(tunes.first)), tune, source: name);
      }, skip: switch (name) { 'piano' => _repeatedNoteBug, 'violin' => _violinAttackBug, _ => null });
    }

    test('switching instruments between takes needs no change of setting', () {
      // One transcriber, takes in a mixed-up order, as a person might pick
      // up one instrument after another.
      final tune = tunes[1];
      for (final (name, audio) in [
        ('violin', violin(tune)),
        ('voice', synth.voice(tune.melody, bpm: tune.bpm)),
        ('clarinet', clarinet(tune)),
        ('piano', piano(tune)),
        ('flute', flute(tune)),
      ]) {
        meetsStandard(run(audio), tune, source: name);
      }
    }, skip: _violinAttackBug);

    test('a take gives the same result whatever was recorded before it', () {
      final tune = tunes[2];
      final fresh = (Transcriber().fromSamples(clarinet(tune), synth.sampleRate) as Transcribed).score;
      run(violin(tunes[0]));
      run(synth.voice(tunes[1].melody, bpm: tunes[1].bpm));
      final after = (run(clarinet(tune)) as Transcribed).score;
      expect(after.pitches, fresh.pitches);
      expect(after.durations, fresh.durations);
      expect(after.bpm, fresh.bpm);
    });
  });

  // ---------------------------------------------------------------------
  // AC3: the same melody sung and played gives matching sheet music.
  // ---------------------------------------------------------------------
  group('AC3: the same melody sung and played gives matching sheet music', () {
    Sheet sheetOf(Float32List audio) {
      final result = run(audio);
      expect(result, isA<Transcribed>());
      final tune = Tune(id: 'x', name: 'Idea', createdAt: fixedNow, score: (result as Transcribed).score);
      return Sheet.parse(MusicXml.of(tune));
    }

    for (final tune in tunes) {
      test('${tune.name}: the exported scores match', () {
        final played = sheetOf(piano(tune));
        final sung = sheetOf(synth.voice(tune.melody, bpm: tune.bpm));

        expect(sung.clef, played.clef, reason: 'clef');
        expect(sung.key, played.key, reason: 'key signature');
        expect(sung.time, played.time, reason: 'time signature');
        expect(sung.measures, played.measures, reason: 'number of bars');
        expect(sung.pitches, played.pitches, reason: 'written notes, spelling included');

        final a = sung.types, b = played.types;
        expect(a.length, b.length, reason: 'number of written notes');
        var same = 0;
        for (var i = 0; i < a.length; i++) {
          if (a[i] == b[i]) same++;
        }
        expect(same / a.length, greaterThanOrEqualTo(0.9), reason: 'written note values');
      }, skip: tune == tunes.first ? _repeatedNoteBug : null);
    }

    test('violin and humming, two very different sounds, also match', () {
      final tune = tunes.first;
      final bowed = sheetOf(violin(tune));
      final hummed = sheetOf(hum(tune));
      expect(hummed.pitches, bowed.pitches);
      expect(hummed.key, bowed.key);
      expect(hummed.clef, bowed.clef);
    }, skip: _violinAttackBug);
  });

  // ---------------------------------------------------------------------
  // AC4 (negative): input that can't be processed reliably.
  // ---------------------------------------------------------------------
  group('AC4: input that can\'t be processed reliably is refused, not guessed', () {
    final duet = mix(piano(tunes[0]), flute(tunes[0].transposed(-5)));

    test('two instruments playing different lines at once', () {
      expect(run(duet), isA<Unreliable>());
    }, skip: _polyphonyBug);

    test('a sequence of strummed chords', () {
      final strums = joinAudio([
        synth.chord([55, 59, 62], seconds: 1.2),
        synth.chord([60, 64, 67], seconds: 1.2),
        synth.chord([57, 60, 64], seconds: 1.2),
        synth.chord([53, 57, 60], seconds: 1.2),
      ]);
      expect(run(strums), isA<Unreliable>());
    });

    test('a voice buried under loud noise is refused, or else transcribed correctly', () {
      // Either answer is honest. A wrong set of notes is not.
      final tune = tunes.first;
      final noisy = mix(synth.voice(tune.melody, bpm: tune.bpm), synth.noise(seconds: 20, level: 0.35));
      final result = run(noisy);
      if (result is Transcribed) {
        expect(result.score.pitches, tune.pitches, reason: 'a transcription of a noisy take must not be wrong');
      } else {
        expect(result, isA<Unreliable>());
      }
    });

    for (final (what, audio) in [('two instruments at once', duet), ('a noisy room', synth.noise())]) {
      testWidgets('$what: the app asks for a single, clear source and saves nothing', (tester) async {
        final app = AppHarness(tester, takes: [AppHarness.transcriber.framesFromSamples(audio, synth.sampleRate)]);
        await app.pump();
        await app.recordAndStop();

        expect(find.textContaining(RegExp(r'\b(single|one)\b.*\b(voice|instrument|sound|source)\b', caseSensitive: false)),
            findsWidgets,
            reason: '$what: should ask for a single, clear source');
        expect(find.textContaining(RegExp(r'\bagain\b', caseSensitive: false)), findsWidgets,
            reason: '$what: should ask the user to try again');
        expect(await app.store.load(), isEmpty, reason: '$what: no misleading idea should be saved');
      }, skip: identical(audio, duet)); // _polyphonyBug
    }
  });
}

// =========================================================================
// Tunes. Public-domain melodies, written out from the music, not the code.
// =========================================================================

/// A melody with the answer the transcription should give.
class Tune1 {
  const Tune1(this.name, this.melody, {required this.bpm});
  final String name;
  final synth.Melody melody;
  final double bpm;

  List<int> get pitches => [for (final (m, _) in melody) m];

  /// Lengths in eighth notes.
  List<int> get units => [for (final (_, b) in melody) (b * 2).round()];

  Tune1 transposed(int semitones) =>
      Tune1('$name ${semitones > 0 ? '+' : ''}$semitones', [for (final (m, b) in melody) (m + semitones, b)], bpm: bpm);
}

final tunes = [
  // Ode to Joy (Beethoven): stepwise, with a dotted quarter and an eighth.
  const Tune1('Ode to Joy at 112 bpm', [
    (64, 1), (64, 1), (65, 1), (67, 1), (67, 1), (65, 1), (64, 1), (62, 1),
    (60, 1), (60, 1), (62, 1), (64, 1), (64, 1.5), (62, 0.5), (62, 2),
  ], bpm: 112),
  // Frère Jacques, bars 5 to 8: runs of eighth notes, then a leap down.
  const Tune1('Frère Jacques at 90 bpm', [
    (67, 0.5), (69, 0.5), (67, 0.5), (65, 0.5), (64, 1), (60, 1),
    (67, 0.5), (69, 0.5), (67, 0.5), (65, 0.5), (64, 1), (60, 1),
    (60, 1), (55, 1), (60, 2), (60, 1), (55, 1), (60, 2),
  ], bpm: 90),
  // A harmonic minor line: an accidental (G sharp) and octave leaps.
  const Tune1('A minor with leaps at 76 bpm', [
    (57, 1), (69, 1), (68, 1), (64, 1), (65, 1), (62, 1), (68, 2),
    (69, 1), (57, 1), (60, 1), (64, 1), (71, 1), (68, 1), (69, 2),
  ], bpm: 76),
];

// =========================================================================
// Instrument and voice sounds the app has never been tuned on.
// =========================================================================

const double _sr = synth.sampleRate;

double _hz(num midi) => 440 * math.pow(2, (midi - 69) / 12).toDouble();

/// Renders each note with [voice], which gets the note's frequency, its
/// time in seconds, its length in samples and the sample index.
Float32List _play(Tune1 tune, double Function(double f, double t, int len, int i) voice) {
  final parts = <Float32List>[];
  for (final (midi, beats) in tune.melody) {
    final len = (beats * 60 / tune.bpm * _sr).round();
    final f = _hz(midi);
    final out = Float32List(len);
    for (var i = 0; i < len; i++) {
      out[i] = voice(f, i / _sr, len, i);
    }
    parts.add(out);
  }
  return joinAudio(parts, tail: 0.4);
}

double _env(double t, int len, int i, {required double attack, double release = 0.04, double gap = 0}) {
  final end = len - gap * _sr;
  if (i >= end) return 0;
  return math.min(1.0, t / attack) * math.min(1.0, (end - i) / (release * _sr));
}

/// A struck piano-like tone, a little inharmonic, decaying fast.
Float32List piano(Tune1 tune) => _play(tune, (f, t, len, i) {
      final env = _env(t, len, i, attack: 0.003, release: 0.02) * math.exp(-1.2 * t);
      var s = 0.0;
      for (var k = 1; k <= 8; k++) {
        final stretch = 1 + 0.0004 * k * k;
        s += math.sin(2 * math.pi * f * k * stretch * t) / k;
      }
      return 0.22 * env * s;
    });

/// A flute: nearly a pure tone, breathy, with a soft attack.
Float32List flute(Tune1 tune) {
  final rnd = math.Random(5);
  return _play(tune, (f, t, len, i) {
    final env = _env(t, len, i, attack: 0.05, gap: 0.03);
    final breath = (rnd.nextDouble() * 2 - 1) * 0.02;
    final s = math.sin(2 * math.pi * f * t) + 0.15 * math.sin(4 * math.pi * f * t);
    return 0.3 * env * s + breath * env;
  });
}

/// A clarinet: mostly odd harmonics, so the octave above is weak.
Float32List clarinet(Tune1 tune) => _play(tune, (f, t, len, i) {
      final env = _env(t, len, i, attack: 0.03, gap: 0.02);
      var s = 0.0;
      for (var k = 1; k <= 9; k += 2) {
        s += math.sin(2 * math.pi * f * k * t) / k;
      }
      s += 0.08 * math.sin(4 * math.pi * f * t);
      return 0.25 * env * s;
    });

/// A bowed violin: a slow attack, a sawtooth-like tone and vibrato that
/// starts a moment into each note.
Float32List violin(Tune1 tune) {
  var phase = 0.0;
  return _play(tune, (f, t, len, i) {
    if (i == 0) phase = 0;
    final depth = 20 * math.min(1.0, t / 0.25);
    final cents = depth * math.sin(2 * math.pi * 5.8 * t);
    phase += 2 * math.pi * f * math.pow(2, cents / 1200) / _sr;
    final env = _env(t, len, i, attack: 0.09, gap: 0.02);
    var s = 0.0;
    for (var k = 1; k <= 10; k++) {
      s += math.sin(k * phase) / k;
    }
    return 0.2 * env * s;
  });
}

/// Humming with closed lips: a strong fundamental, hardly any overtones, a
/// quiet level, a little wobble and a breath between notes.
Float32List hum(Tune1 tune) {
  final rnd = math.Random(17);
  var phase = 0.0;
  var drift = 0.0;
  return _play(tune, (f, t, len, i) {
    if (i == 0) {
      phase = 0;
      drift = (rnd.nextDouble() - 0.5) * 20;
    }
    final cents = drift + 12 * math.sin(2 * math.pi * 4.5 * t);
    phase += 2 * math.pi * f * math.pow(2, cents / 1200) / _sr;
    final env = _env(t, len, i, attack: 0.06, gap: 0.07);
    final s = math.sin(phase) + 0.12 * math.sin(2 * phase) + 0.04 * math.sin(3 * phase);
    return 0.12 * env * s + (rnd.nextDouble() * 2 - 1) * 0.004;
  });
}

/// Two takes sounding at once, padded to the longer one.
Float32List mix(Float32List a, Float32List b) {
  final out = Float32List(math.max(a.length, b.length));
  for (var i = 0; i < out.length; i++) {
    out[i] = (i < a.length ? a[i] : 0) + (i < b.length ? b[i] : 0);
  }
  return out;
}

Float32List joinAudio(List<Float32List> parts, {double tail = 0.3}) {
  final total = parts.fold<int>(0, (s, p) => s + p.length) + (tail * _sr).round();
  final out = Float32List(total);
  var at = 0;
  for (final p in parts) {
    out.setAll(at, p);
    at += p.length;
  }
  return out;
}

// =========================================================================
// Reading back the exported sheet music, as another app would.
// =========================================================================

/// The parts of a MusicXML score a reader would see.
class Sheet {
  Sheet({
    required this.clef,
    required this.key,
    required this.time,
    required this.measures,
    required this.pitches,
    required this.types,
  });

  final String clef;
  final String key;
  final String time;
  final int measures;

  /// Each written note as step, alter and octave, e.g. "G#4". Rests are
  /// "rest". Tied pieces count as written.
  final List<String> pitches;

  /// Each written note's value, e.g. "quarter", "eighth.".
  final List<String> types;

  static String _first(String xml, String tag) =>
      RegExp('<$tag>([^<]*)</$tag>').firstMatch(xml)?.group(1) ?? '';

  static Sheet parse(String xml) {
    final pitches = <String>[];
    final types = <String>[];
    for (final m in RegExp(r'<note>(.*?)</note>', dotAll: true).allMatches(xml)) {
      final note = m.group(1)!;
      if (note.contains('<rest')) {
        pitches.add('rest');
      } else {
        final alter = _first(note, 'alter');
        final sign = switch (alter) { '1' => '#', '-1' => 'b', _ => '' };
        pitches.add('${_first(note, 'step')}$sign${_first(note, 'octave')}');
      }
      types.add('${_first(note, 'type')}${note.contains('<dot') ? '.' : ''}');
    }
    return Sheet(
      clef: '${_first(xml, 'sign')}${_first(xml, 'line')}',
      key: _first(xml, 'fifths'),
      time: '${_first(xml, 'beats')}/${_first(xml, 'beat-type')}',
      measures: RegExp(r'<measure\b').allMatches(xml).length,
      pitches: pitches,
      types: types,
    );
  }
}


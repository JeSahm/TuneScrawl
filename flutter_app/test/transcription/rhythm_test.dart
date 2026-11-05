import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/transcription/pitch_frame.dart';
import 'package:tunescrawl/transcription/transcriber.dart';

import '../support/synth.dart' as synth;

/// Rhythm as people actually perform it: other tempos, mixed note lengths,
/// uneven timing, drifting tempo, and the live microphone's irregular frames.
void main() {
  final transcriber = Transcriber();

  /// "Ode to Joy", last line: quarters, then a dotted quarter, eighth and half.
  const ode = <(int, double)>[
    (64, 1), (64, 1), (65, 1), (67, 1), (67, 1), (65, 1), (64, 1), (62, 1),
    (60, 1), (60, 1), (62, 1), (64, 1), (64, 1.5), (62, 0.5), (62, 2),
  ];

  /// Runs of eighths among quarters and halves.
  const eighths = <(int, double)>[
    (60, .5), (62, .5), (64, .5), (65, .5), (67, 1), (67, 1),
    (69, .5), (69, .5), (69, .5), (69, .5), (67, 2),
    (65, 1), (65, 1), (64, 1), (64, 1), (62, 1), (62, 1), (60, 2),
  ];

  /// Plays [melody] note by note, each beat stretched by up to [jitter] and
  /// the tempo changing by [drift] per note, as a person would.
  Float32List perform(synth.Melody melody,
      {double bpm = 100, double jitter = 0, double drift = 0, int seed = 1, bool voice = false}) {
    final rnd = math.Random(seed);
    final tail = (0.3 * synth.sampleRate).round();
    final parts = <Float32List>[];
    var b = bpm;
    for (final (midi, beats) in melody) {
      b *= 1 + drift;
      final note = [(midi, beats * (1 + (rnd.nextDouble() * 2 - 1) * jitter))];
      final x = voice ? synth.voice(note, bpm: b, seed: rnd.nextInt(1000)) : synth.instrument(note, bpm: b);
      parts.add(Float32List.sublistView(x, 0, x.length - tail));
    }
    final out = Float32List(parts.fold<int>(0, (s, p) => s + p.length) + tail);
    var at = 0;
    for (final p in parts) {
      out.setAll(at, p);
      at += p.length;
    }
    return out;
  }

  /// Frames as the browser microphone delivers them: a timer that fires every
  /// 30-42 ms and now and then stalls, each tick reading the latest window.
  List<PitchFrame> live(Float32List samples, {int seed = 1}) {
    final rnd = math.Random(seed);
    final out = <PitchFrame>[];
    for (var now = 0.05; now * synth.sampleRate < samples.length;) {
      final end = (now * synth.sampleRate).round();
      out.add(transcriber.analyse(Float32List.sublistView(samples, end - 2048, end), synth.sampleRate, now));
      now += 0.03 + rnd.nextDouble() * 0.012 + (rnd.nextDouble() < 0.05 ? 0.06 : 0);
    }
    return out;
  }

  void expectMelody(Transcription r, synth.Melody melody) {
    expect(r, isA<Transcribed>(), reason: 'expected notation, got $r');
    final s = (r as Transcribed).score;
    expect(s.pitches, [for (final (m, _) in melody) m]);
    expect(s.durations, [for (final (_, b) in melody) (b * 2).round()]);
  }

  Transcription of(Float32List s) => transcriber.fromSamples(s, synth.sampleRate);

  group('at other tempos', () {
    for (final bpm in [70.0, 100.0, 130.0]) {
      test('$bpm bpm, played', () => expectMelody(of(perform(ode, bpm: bpm)), ode));
      test('$bpm bpm, sung', () => expectMelody(of(perform(ode, bpm: bpm, voice: true)), ode));
      test('$bpm bpm finds the tempo', () {
        expect((of(perform(synth.twinkle, bpm: bpm)) as Transcribed).score.bpm, closeTo(bpm, 2));
      });
    }
    test('runs of eighths', () => expectMelody(of(perform(eighths)), eighths));
  });

  group('performed by a person', () {
    for (final seed in [1, 2, 3]) {
      test('uneven note lengths (seed $seed)', () {
        expectMelody(of(perform(ode, jitter: 0.08, seed: seed, voice: true)), ode);
      });
    }
    test('slowing down through the phrase', () {
      expectMelody(of(perform(synth.twinkle, drift: -0.01)), synth.twinkle);
    });
    test('speeding up through the phrase', () {
      expectMelody(of(perform(synth.twinkle, drift: 0.01)), synth.twinkle);
    });
  });

  group('from the live microphone', () {
    for (final seed in [1, 2, 3]) {
      test('a stalled timer does not split a held note (seed $seed)', () {
        expectMelody(transcriber.fromFrames(live(perform(ode, voice: true), seed: seed)), ode);
        expectMelody(transcriber.fromFrames(live(synth.voice(synth.twinkle), seed: seed)), synth.twinkle);
      });
    }
  });
}

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/transcription/transcriber.dart';

import '../support/synth.dart' as synth;

/// Story 3: accurate transcription from voice or instrument.
/// One group per acceptance criterion in docs/backlog.md.
void main() {
  final transcriber = Transcriber();
  final expectedPitches = [for (final (m, _) in synth.twinkle) m];
  final expectedUnits = [for (final (_, b) in synth.twinkle) (b * 2).round()];

  Score transcribe(Float32List samples) {
    final result = transcriber.fromSamples(samples, synth.sampleRate);
    expect(result, isA<Transcribed>(), reason: 'expected notation, got $result');
    return (result as Transcribed).score;
  }

  late Score played, sung;
  setUpAll(() {
    played = transcribe(synth.instrument(synth.twinkle));
    sung = transcribe(synth.voice(synth.twinkle));
  });

  group('played on an instrument', () {
    test('gets every pitch right', () => expect(played.pitches, expectedPitches));
    test('gets the rhythm right', () => expect(played.durations, expectedUnits));
    test('finds the tempo', () => expect(played.bpm, closeTo(100, 5)));
  });

  group('sung or hummed, to the same standard as an instrument', () {
    test('gets every pitch right', () => expect(sung.pitches, expectedPitches));
    test('gets the rhythm right', () => expect(sung.durations, expectedUnits));
    test('finds the tempo', () => expect(sung.bpm, closeTo(100, 5)));

    for (final seed in [1, 2, 3, 4, 5]) {
      test('holds up across different singers (seed $seed)', () {
        final s = transcribe(synth.voice(synth.twinkle, seed: seed));
        expect(s.pitches, expectedPitches);
      });
    }

    test('works for a low voice in bass clef', () {
      final low = [for (final (m, b) in synth.twinkle) (m - 12, b)];
      final s = transcribe(synth.voice(low));
      expect(s.pitches, [for (final m in expectedPitches) m - 12]);
      expect(s.clef, Clef.bass);
    });
  });

  group('no instrument has to be chosen', () {
    test('the same call, given only audio, handles both sources', () {
      Transcription run(Float32List audio) => transcriber.fromSamples(audio, synth.sampleRate);
      expect(run(synth.instrument(synth.twinkle)), isA<Transcribed>());
      expect(run(synth.voice(synth.twinkle)), isA<Transcribed>());
    });

    test('the API has no instrument setting', () {
      // The signature is the contract: audio and a sample rate, nothing else.
      expect(
        transcriber.fromSamples.runtimeType.toString(),
        '(Float32List, double) => Transcription',
      );
    });
  });

  group('the same melody sung and played', () {
    test('gives the same notes', () => expect(sung.pitches, played.pitches));

    test('gives near-identical rhythm', () {
      final a = sung.durations, b = played.durations;
      expect(a.length, b.length);
      var same = 0;
      for (var i = 0; i < a.length; i++) {
        expect((a[i] - b[i]).abs(), lessThanOrEqualTo(1), reason: 'note $i');
        if (a[i] == b[i]) same++;
      }
      expect(same / a.length, greaterThanOrEqualTo(0.9));
    });

    test('lands on the same clef and a tempo within 5 bpm', () {
      expect(sung.clef, played.clef);
      expect((sung.bpm - played.bpm).abs(), lessThanOrEqualTo(5));
    });
  });

  group('input the app cannot reliably process', () {
    Transcription of(Float32List s) => transcriber.fromSamples(s, synth.sampleRate);

    test('a chord (several notes at once) is flagged, not guessed', () {
      expect(of(synth.chord([60, 64, 67])), isA<Unreliable>());
      expect(of(synth.chord([57, 60, 64])), isA<Unreliable>());
    });

    test('broadband noise is flagged as having no clear pitch', () {
      final r = of(synth.noise());
      expect(r, isA<Unreliable>());
      expect((r as Unreliable).reason, UnreliableReason.noClearPitch);
    });

    test('near-silence is flagged as too quiet', () {
      final r = of(synth.silence());
      expect(r, isA<Unreliable>());
      expect((r as Unreliable).reason, UnreliableReason.tooQuiet);
    });
  });
}

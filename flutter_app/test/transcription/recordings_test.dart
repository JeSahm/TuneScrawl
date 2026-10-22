import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/transcription/transcriber.dart';

import '../support/wav.dart';

/// Real recordings, when present. See test/fixtures/README.md.
/// For each melody NAME, NAME.sung.wav and NAME.played.wav must give the
/// same notes. Skipped until recordings are added.
void main() {
  final dir = Directory('test/fixtures');
  final sung = dir.existsSync()
      ? (dir.listSync().whereType<File>().where((f) => f.path.endsWith('.sung.wav')).toList()
        ..sort((a, b) => a.path.compareTo(b.path)))
      : <File>[];

  if (sung.isEmpty) {
    test('real sung and played recordings match', () {}, skip: 'No recordings in test/fixtures yet');
    return;
  }

  final transcriber = Transcriber();
  for (final s in sung) {
    final played = File(s.path.replaceFirst('.sung.wav', '.played.wav'));
    final name = s.uri.pathSegments.last.replaceFirst('.sung.wav', '');
    test('$name: sung and played give the same notes', () {
      expect(played.existsSync(), isTrue, reason: 'missing ${played.path}');
      Score of(File f) {
        final wav = readWav(f);
        final r = transcriber.fromSamples(wav.samples, wav.sampleRate);
        expect(r, isA<Transcribed>(), reason: '${f.path} was judged unreliable: $r');
        return (r as Transcribed).score;
      }

      final a = of(s), b = of(played);
      // Same melody, possibly an octave apart (a low voice and a high instrument).
      final shift = ((b.pitches.first - a.pitches.first) / 12).round() * 12;
      expect([for (final p in a.pitches) p + shift], b.pitches);
    });
  }
}

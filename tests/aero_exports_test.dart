import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/library/midi_file.dart';
import 'package:tunescrawl/library/tune_edits.dart';
import 'package:tunescrawl/transcription/transcriber.dart';
import 'package:tunescrawl/ui/pdf_score.dart';

import '../support/scores.dart';

/// The files the Aero design's Export buttons save, and the tempo and key
/// shown beside them.
void main() {
  group('MIDI', () {
    final t = tuneOf(threeBars(), name: 'Bus stop riff');
    final bytes = MidiFile.of(t);

    test('is a single-track Standard MIDI File', () {
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'MThd');
      expect(bytes.sublist(8, 10), [0, 0], reason: 'format 0');
      expect(bytes.sublist(12, 14), [0x01, 0xE0], reason: '480 ticks a quarter');
      expect(String.fromCharCodes(bytes.sublist(14, 18)), 'MTrk');
      final length = bytes[18] << 24 | bytes[19] << 16 | bytes[20] << 8 | bytes[21];
      expect(bytes.length, 22 + length, reason: 'the track length matches its bytes');
      expect(bytes.sublist(bytes.length - 3), [0xFF, 0x2F, 0x00], reason: 'ends with end-of-track');
    });

    test('sounds exactly the written notes, ties joined, at the written tempo', () {
      final ons = <int>[];
      for (var i = 22; i + 2 < bytes.length; i++) {
        if (bytes[i] == 0x90 && bytes[i + 2] > 0) ons.add(bytes[i + 1]);
      }
      expect(ons, t.score.pitches);
      final tempo = bytes.indexOf(0x51);
      expect(bytes[tempo - 1], 0xFF);
      final usPerQuarter = bytes[tempo + 2] << 16 | bytes[tempo + 3] << 8 | bytes[tempo + 4];
      expect(usPerQuarter, (60000000 / t.score.bpm).round());
    });

    test('is named after the idea', () => expect(MidiFile.fileName(t), 'Bus stop riff.mid'));
  });

  group('PDF', () {
    final long = scoreOf([
      for (var bar = 0; bar < 30; bar++) ...[n(60 + bar % 8, 4, bar * 8), n(62, 4, bar * 8 + 4)],
    ]);
    final t = tuneOf(long, name: 'A (long) idea');
    final pdf = String.fromCharCodes(PdfScore.of(t));

    test('is a PDF whose cross-reference table points at every object', () {
      expect(pdf, startsWith('%PDF-1.4'));
      expect(pdf.trimRight(), endsWith('%%EOF'));
      final xref = int.parse(RegExp(r'startxref\n(\d+)').firstMatch(pdf)!.group(1)!);
      expect(pdf.substring(xref, xref + 4), 'xref');
      final offsets = RegExp(r'(\d{10}) 00000 n').allMatches(pdf).map((m) => int.parse(m.group(1)!)).toList();
      for (final (i, o) in offsets.indexed) {
        expect(pdf.substring(o), startsWith('${i + 1} 0 obj'), reason: 'object ${i + 1}');
      }
    });

    test('runs onto more pages when the tune is long, numbering them', () {
      final pages = RegExp('/Type /Page ').allMatches(pdf).length;
      expect(pages, greaterThan(1));
      expect(pdf, contains('(1 of $pages) Tj'));
    });

    test('carries the title, with brackets escaped, and the tempo', () {
      expect(pdf, contains(r'(A \(long\) idea) Tj'));
      expect(pdf, contains('(Tempo 100) Tj'));
    });

    test('prints standard notation only: bar numbers, but no letter names', () {
      expect(pdf, contains('(30) Tj'), reason: 'the last bar is numbered');
      expect(RegExp(r'\(([A-G]#?)\) Tj').hasMatch(pdf), isFalse);
    });

    test('is named after the idea', () => expect(PdfScore.fileName(t), 'A long idea.pdf'));
  });

  group('key', () {
    test('Twinkle in C is in C major', () {
      final k = KeyFinder.of(threeBars())!;
      expect('$k', 'C major');
    });

    test('a tune circling A with C and E is in A minor', () {
      final s = scoreOf([
        n(69, 4, 0), n(72, 2, 4), n(76, 2, 6), n(74, 2, 8), n(72, 2, 10), n(71, 2, 12), n(69, 2, 14),
        n(64, 4, 16), n(69, 4, 20),
      ]);
      expect('${KeyFinder.of(s)}', 'A minor');
    });

    test('a score of rests has no key', () => expect(KeyFinder.of(scoreOf([r(8, 0)])), isNull));
  });

  group('tempo', () {
    test('changes how fast it plays, not what is written', () {
      final t = tuneOf(threeBars());
      final faster = TuneEdits.setTempo(t, 120);
      expect(faster.score.bpm, 120);
      expect(faster.score.unitSeconds, closeTo(0.25, 1e-9));
      expect(faster.score.events, t.score.events);
    });

    test('stays within the range a tune can be played at', () {
      final t = tuneOf(threeBars());
      expect(TuneEdits.setTempo(t, 10).score.bpm, TuneEdits.minBpm);
      expect(TuneEdits.setTempo(t, 999).score.bpm, TuneEdits.maxBpm);
    });
  });
}

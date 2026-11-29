import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/library/midi_file.dart';
import 'package:tunescrawl/library/music_xml.dart';
import 'package:tunescrawl/library/tune.dart';
import 'package:tunescrawl/library/tune_edits.dart';
import 'package:tunescrawl/transcription/transcriber.dart';
import 'package:tunescrawl/ui/glossary.dart';
import 'package:tunescrawl/ui/staff_painter.dart';

import '../support/app_harness.dart';
import '../support/scores.dart';
import '../support/synth.dart' as synth;

/// An editable key signature: it changes how notes are written (spelling,
/// accidentals, the signature after the clef), never how they sound.
void main() {
  group('spelling', () {
    String name(int midi, int fifths) => KeySignature.spell(midi, fifths).name;

    test('a black key is a sharp in C and sharp keys, a flat in flat keys', () {
      expect(name(70, 0), 'A#');
      expect(name(70, 2), 'A#');
      expect(name(70, -1), 'Bb');
      expect(name(63, -3), 'Eb');
    });

    test('notes in the key are spelled as the key spells them', () {
      expect(name(65, 6), 'E#', reason: 'F# major has E#, not F');
      expect(name(71, -6), 'Cb', reason: 'Gb major has Cb, not B');
      expect(KeySignature.spell(71, -6).octave, 5, reason: 'Cb5 sounds as B4');
      expect(KeySignature.spell(60, 7).octave, 3, reason: 'B#3 sounds as C4');
    });

    test('the staff names notes for the key', () {
      expect(StaffPainter.noteName(70), 'A#');
      expect(StaffPainter.noteName(70, -2), 'Bb');
    });

    test('a heard key is written with the fewest sharps or flats', () {
      expect(KeySignature.of(const MusicKey(7, major: true)), 1, reason: 'G major');
      expect(KeySignature.of(const MusicKey(4, major: false)), 1, reason: 'E minor');
      expect(KeySignature.of(const MusicKey(2, major: false)), -1, reason: 'D minor');
      expect(KeySignature.of(const MusicKey(3, major: true)), -3, reason: 'Eb major');
      expect(KeySignature.of(const MusicKey(6, major: true)), 6, reason: 'F# major');
    });

    test('signatures are named plainly', () {
      expect(KeySignature.countName(0), 'No sharps or flats');
      expect(KeySignature.countName(1), '1 sharp');
      expect(KeySignature.countName(-3), '3 flats');
      expect(KeySignature.majorName(-2), 'Bb');
      expect(KeySignature.minorName(-2), 'G');
    });
  });

  group('accidentals', () {
    Score inKey(List<ScoreEvent> events, int fifths) =>
        TuneEdits.setKeySignature(tuneOf(scoreOf(events)), fifths).score;

    test('in C a sharp is shown each time, and a natural cancels it', () {
      final s = inKey([n(66, 2, 0), n(66, 2, 2), n(65, 2, 4), r(2, 6), n(65, 8, 8)], 0);
      expect(KeySignature.accidentals(s), [1, 1, 0, null, null], reason: 'a new bar starts clean');
    });

    test('in G an F needs a natural, and F# after it needs its sharp back', () {
      final s = inKey([n(66, 2, 0), n(65, 2, 2), n(66, 2, 4), n(67, 2, 6)], 1);
      expect(KeySignature.accidentals(s), [null, 0, 1, null]);
    });

    test('in Bb major the key’s Bb and Eb need no sign', () {
      final s = inKey([n(70, 2, 0), n(63, 2, 2), n(64, 4, 4)], -2);
      expect(KeySignature.accidentals(s), [null, null, 0]);
    });

    test('a note tied on into the next bar gets no sign', () {
      final s = inKey([n(66, 8, 0, tie: true), n(66, 8, 8)], 0);
      expect(KeySignature.accidentals(s), [1, null]);
    });
  });

  group('keeping it', () {
    final t = TuneEdits.setKeySignature(tuneOf(threeBars()), -2);

    test('changing it leaves the notes alone', () {
      expect(t.score.fifths, -2);
      expect(t.score.pitches, threeBars().pitches);
      expect(TuneEdits.setKeySignature(t, 12).score.fifths, 7, reason: 'at most seven');
    });

    test('it is saved, and older tunes load with none', () {
      expect(Tune.fromJson(t.toJson()).score.fifths, -2);
      final old = tuneOf(threeBars()).toJson();
      (old['score']! as Map).remove('fifths');
      expect(Tune.fromJson(old).score.fifths, 0);
    });

    test('other edits keep it', () {
      expect(TuneEdits.setTempo(t, 120).score.fifths, -2);
      expect(TuneEdits.deleteBar(t, 0).score.fifths, -2);
      expect(TuneEdits.setPitch(t, 0, 61).score.fifths, -2);
      expect(TuneEdits.appendTake(t, threeBars()).score.fifths, -2);
      expect(TuneEdits.bars(t.score, 1, 1).fifths, -2, reason: 'each printed line repeats it');
    });
  });

  group('exports', () {
    // Bb (in the key), E natural (not in it), C#.
    final t = TuneEdits.setKeySignature(tuneOf(scoreOf([n(70, 2, 0), n(64, 2, 2), n(61, 4, 4)])), -2);

    test('MusicXML writes the signature and spells notes for it', () {
      final xml = MusicXml.of(t);
      expect(xml, contains('<key><fifths>-2</fifths></key>'));
      expect(xml, contains('<step>B</step><alter>-1</alter><octave>4</octave>'));
      expect(xml, contains('<step>E</step><octave>4</octave>'));
      expect(xml, contains('<step>D</step><alter>-1</alter><octave>4</octave>'), reason: 'C# is Db in a flat key');
      expect('<accidental>natural</accidental>'.allMatches(xml).length, 1);
      expect('<accidental>flat</accidental>'.allMatches(xml).length, 1, reason: 'Bb is in the key');
    });

    test('MIDI carries the signature', () {
      final bytes = MidiFile.of(t);
      final at = bytes.indexOf(0x59);
      expect(bytes.sublist(at - 1, at + 3), [0xFF, 0x59, 0x02, 0xFE], reason: 'two flats');
      expect(bytes[at + 3], KeyFinder.of(t.score)!.major ? 0 : 1, reason: 'major or minor, as heard');
    });

    test('a tune with no signature writes the same MIDI as before', () {
      expect(MidiFile.of(tuneOf(threeBars())).contains(0x59), isFalse);
    });
  });

  test('tapping the signature explains it', () {
    final s = TuneEdits.setKeySignature(tuneOf(threeBars()), 3).score;
    final mid = StaffPainter.top + 2 * StaffPainter.gap;
    expect(StaffPainter.elementAt(s, Offset(StaffPainter.keyX + 4, mid)), 'key signature');
    expect(StaffPainter.elementAt(s, Offset(30, mid)), 'treble clef');
    expect(Glossary.entries, containsPair('key signature', isNotEmpty));
    expect(StaffPainter.leftOf(s), greaterThan(StaffPainter.left), reason: 'the music moves over to fit it');
  });

  group('in the app', () {
    final frames = AppHarness.transcriber.framesFromSamples(synth.voice(synth.twinkle), synth.sampleRate);
    setUpAll(loadFonts);

    testWidgets('tapping the key opens a menu of key signatures, and the choice is saved', (tester) async {
      final app = AppHarness(tester, takes: [frames]);
      await app.pump();
      await app.recordAndStop();
      String key() => tester.widget<Text>(find.byKey(const Key('music-key'))).data!;
      expect(key(), 'C', reason: 'Twinkle sounds like C major');

      await app.tap(const Key('key-menu'));
      expect(find.text('Bb major / G minor'), findsOneWidget);
      expect(find.text('No sharps or flats · sounds like this'), findsOneWidget);
      await app.tap(const Key('key--2'));

      expect((await app.store.load()).single.score.fifths, -2);
      expect(key(), 'Bb');
      final painter = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((p) => p.painter)
          .whereType<StaffPainter>()
          .single;
      expect(painter.score!.fifths, -2);

      await app.tap(const Key('key-menu'));
      await app.tap(const Key('key-0'));
      expect((await app.store.load()).single.score.fifths, 0);
      expect(key(), 'C');
    });
  });
}

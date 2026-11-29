import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/library/tune_edits.dart';

import '../support/scores.dart';

void main() {
  final tune = tuneOf(threeBars());

  test('the sample tune reads as expected', () {
    expect(tune.score.pitches, [60, 62, 64, 65, 67, 69, 71, 72]);
    expect(tune.score.durations, [2, 2, 2, 2, 4, 2, 4, 4]);
    expect(TuneEdits.barCount(tune.score), 3);
  });

  group('rename', () {
    test('sets the new name, trimmed', () => expect(TuneEdits.rename(tune, '  Chorus  ').name, 'Chorus'));
    test('ignores an empty name', () => expect(TuneEdits.rename(tune, '   ').name, 'Test tune'));
    test('leaves the notes alone', () => expect(TuneEdits.rename(tune, 'x').score.pitches, tune.score.pitches));
  });

  group('appendTake', () {
    final take = scoreOf([n(74, 4, 0), n(76, 4, 4)]);
    final joined = TuneEdits.appendTake(tune, take);

    test('keeps every original note first, then adds the new ones',
        () => expect(joined.score.pitches, [...tune.score.pitches, 74, 76]));
    test('puts the new music in a new bar', () {
      expect(TuneEdits.barCount(joined.score), 4);
      expect(joined.score.events.last.at, 28);
    });
    test('keeps the tune’s own tempo', () {
      final fast = TuneEdits.appendTake(tune, scoreOf([n(74, 8, 0)], bpm: 140));
      expect(fast.score.bpm, 100);
    });
    test('counts the new notes', () => expect(joined.score.noteCount, 10));
    test('does not change the original tune', () => expect(tune.score.pitches.length, 8));
  });

  group('setPitch', () {
    test('changes only the chosen note', () {
      final edited = TuneEdits.setPitch(tune, 2, 63);
      expect(edited.score.pitches, [60, 62, 63, 65, 67, 69, 71, 72]);
      expect(edited.score.durations, tune.score.durations);
    });
    test('changes both pieces of a tied note', () {
      final edited = TuneEdits.setPitch(tune, 6, 70);
      expect(edited.score.events[6].midi, 70);
      expect(edited.score.events[7].midi, 70);
      expect(edited.score.pitches[6], 70);
    });
    test('refuses a note that does not exist', () => expect(() => TuneEdits.setPitch(tune, 99, 60), throwsRangeError));
  });

  group('deleteBar', () {
    test('removes the bar and closes the gap', () {
      final cut = TuneEdits.deleteBar(tune, 0);
      expect(cut.score.pitches, [67, 69, 71, 72]);
      expect(cut.score.events.first.at, 0);
      expect(TuneEdits.barCount(cut.score), 2);
    });
    test('leaves the other bars exactly as they were', () {
      final cut = TuneEdits.deleteBar(tune, 1);
      expect(cut.score.events.take(4).map((e) => (e.midi, e.units, e.at)), tune.score.events.take(4).map((e) => (e.midi, e.units, e.at)));
    });
    test('a note tied out of the deleted bar loses its tie', () {
      final cut = TuneEdits.deleteBar(tune, 1);
      // Bar 3's B was the tied piece; it is now a note of its own.
      expect(cut.score.pitches, [60, 62, 64, 65, 71, 72]);
      expect(cut.score.events.any((e) => e.tie), isFalse);
    });
    test('a note tied into the deleted bar loses its tie', () {
      final cut = TuneEdits.deleteBar(tune, 2);
      expect(cut.score.pitches, [60, 62, 64, 65, 67, 69, 71]);
      expect(cut.score.events.last.tie, isFalse);
    });
    test('the last remaining bar cannot be deleted', () {
      final one = tuneOf(scoreOf([n(60, 8, 0)]));
      expect(() => TuneEdits.deleteBar(one, 0), throwsStateError);
    });
  });
}

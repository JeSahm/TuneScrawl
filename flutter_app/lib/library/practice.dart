import '../transcription/transcriber.dart';
import 'tune.dart';
import 'tune_edits.dart';

/// Story 4: a tune broken into short steps to learn one at a time, instead
/// of a whole sheet at once. Every change returns a new [Tune].
class Practice {
  /// Two bars is one short musical phrase.
  static const int barsPerStep = 2;

  static int stepCount(Score s) => (TuneEdits.barCount(s) / barsPerStep).ceil();

  /// First and last bar of [step], counting bars from 1 as people do.
  static (int, int) barsOf(Score s, int step) {
    final first = step * barsPerStep + 1;
    final last = (first + barsPerStep - 1).clamp(first, TuneEdits.barCount(s));
    return (first, last);
  }

  /// Just the bars of [step], moved to the start, so they can be shown and
  /// played on their own. A note tied on into the next step ends here.
  static Score slice(Score s, int step) {
    final from = step * barsPerStep * TuneEdits.bar, to = from + barsPerStep * TuneEdits.bar;
    final events = [
      for (final e in s.events)
        if (e.at >= from && e.at < to)
          ScoreEvent(kind: e.kind, midi: e.midi, units: e.units, at: e.at - from, tie: e.tie),
    ];
    if (events.isNotEmpty && events.last.tie) {
      final e = events.removeLast();
      events.add(ScoreEvent(kind: e.kind, midi: e.midi, units: e.units, at: e.at));
    }
    final probe = Score(bpm: s.bpm, unitSeconds: s.unitSeconds, clef: s.clef, events: events, noteCount: 0);
    return Score(
      bpm: s.bpm,
      unitSeconds: s.unitSeconds,
      clef: s.clef,
      events: events,
      noteCount: probe.pitches.length,
    );
  }

  static bool allDone(Tune t) => t.stepsDone.length >= stepCount(t.score);

  /// Started but not finished: reopening it should go straight to the steps.
  static bool inProgress(Tune t) => (t.stepsDone.isNotEmpty || t.step > 0) && !allDone(t);

  /// The step to show: the saved one, kept within the tune.
  static int current(Tune t) => t.step.clamp(0, stepCount(t.score) - 1);

  static Tune goTo(Tune t, int step) => t.copyWith(step: step.clamp(0, stepCount(t.score) - 1));

  /// Marks [step] done and moves on to the next one not yet done.
  static Tune markDone(Tune t, int step) {
    final done = {...t.stepsDone, step};
    final n = stepCount(t.score);
    var next = step;
    for (var k = 1; k <= n; k++) {
      final i = (step + k) % n;
      if (!done.contains(i)) {
        next = i;
        break;
      }
    }
    return t.copyWith(stepsDone: done, step: next);
  }

  static Tune restart(Tune t) => t.copyWith(stepsDone: const {}, step: 0);
}

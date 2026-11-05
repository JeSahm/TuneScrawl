import 'package:tunescrawl/library/tune.dart';
import 'package:tunescrawl/transcription/transcriber.dart';

import 'app_harness.dart';

ScoreEvent n(int midi, int units, int at, {bool tie = false}) =>
    ScoreEvent(kind: EventKind.note, midi: midi, units: units, at: at, tie: tie);
ScoreEvent r(int units, int at) => ScoreEvent(kind: EventKind.rest, units: units, at: at);

Score scoreOf(List<ScoreEvent> events, {int bpm = 100}) {
  final probe = Score(bpm: bpm, unitSeconds: 30 / bpm, clef: Clef.treble, events: events, noteCount: 0);
  return Score(bpm: bpm, unitSeconds: 30 / bpm, clef: Clef.treble, events: events, noteCount: probe.pitches.length);
}

Tune tuneOf(Score s, {String id = 't1', String name = 'Test tune'}) =>
    Tune(id: id, name: name, createdAt: fixedNow, score: s);

/// Three bars:
///   bar 1: C D E F (quarters)
///   bar 2: G (half), A (quarter), B (quarter, tied into bar 3)
///   bar 3: B (quarter, the tied piece), rest (quarter), C5 (half)
Score threeBars() => scoreOf([
      n(60, 2, 0), n(62, 2, 2), n(64, 2, 4), n(65, 2, 6),
      n(67, 4, 8), n(69, 2, 12), n(71, 2, 14, tie: true),
      n(71, 2, 16), r(2, 18), n(72, 4, 20),
    ]);

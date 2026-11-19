import '../transcription/transcriber.dart';
import 'practice.dart';
import 'tune.dart';

/// Edits to a tune's notation. Every edit returns a new [Tune]; the original
/// is never changed. Scores are always whole 4/4 bars of 8 eighth-note units.
class TuneEdits {
  static const int bar = 8;

  static Tune rename(Tune t, String name) {
    final trimmed = name.trim();
    return trimmed.isEmpty ? t : t.copyWith(name: trimmed);
  }

  /// Adds a new take after the existing music, in new bars. The tune keeps
  /// its own tempo and clef. Finishing a take this way means an interrupted
  /// idea has been picked up again, so it is no longer marked as one.
  static Tune appendTake(Tune t, Score take) {
    final offset = _wholeBars(t.score.totalUnits);
    final events = [
      ...t.score.events,
      for (final e in take.events) _move(e, e.at + offset),
    ];
    return t.copyWith(score: _rebuild(t.score, events), interrupted: false);
  }

  /// Sets the pitch of one heard note (counting from 0, as in [Score.pitches]).
  /// Pieces tied to it across a barline change with it.
  static Tune setPitch(Tune t, int noteIndex, int midi) {
    final evs = t.score.events;
    final start = _eventOfNote(t.score, noteIndex);
    if (start == null) throw RangeError.index(noteIndex, t.score.pitches, 'noteIndex');
    final events = [...evs];
    var i = start;
    while (true) {
      events[i] = _withMidi(evs[i], midi);
      if (!evs[i].tie || i + 1 >= evs.length) break;
      i++;
    }
    return t.copyWith(score: _rebuild(t.score, events));
  }

  /// Removes one bar (counting from 0). Later bars move back to close the
  /// gap. A note tied into or out of the removed bar loses that tie.
  static Tune deleteBar(Tune t, int barIndex) {
    final bars = barCount(t.score);
    if (barIndex < 0 || barIndex >= bars) throw RangeError.index(barIndex, List.filled(bars, 0), 'barIndex');
    if (bars == 1) throw StateError('A tune needs at least one bar. Delete the whole idea instead.');
    final from = barIndex * bar, to = from + bar;
    final events = <ScoreEvent>[];
    for (final e in t.score.events) {
      if (e.at >= from && e.at < to) continue;
      events.add(e.at >= to ? _move(e, e.at - bar) : e);
    }
    // Ties may now point at the wrong note: keep one only when the next event
    // is the same pitch and directly follows.
    for (var i = 0; i < events.length; i++) {
      final e = events[i];
      if (!e.tie) continue;
      final next = i + 1 < events.length ? events[i + 1] : null;
      final ok = next != null && next.isNote && next.midi == e.midi && next.at == e.at + e.units;
      if (!ok) events[i] = _withTie(e, false);
    }
    // Steps after the removed bar now hold different music, so only the
    // learning progress before it still counts.
    final kept = barIndex ~/ Practice.barsPerStep;
    return t.copyWith(
      score: _rebuild(t.score, events),
      stepsDone: {for (final s in t.stepsDone) if (s < kept) s},
      step: t.step < kept ? t.step : kept,
    );
  }

  static int barCount(Score s) => (s.totalUnits / bar).ceil();

  static const int minBpm = 40, maxBpm = 200;

  /// Plays and exports the tune faster or slower. The notes and their
  /// written lengths stay as they are.
  static Tune setTempo(Tune t, int bpm) {
    final b = bpm.clamp(minBpm, maxBpm);
    final s = t.score;
    return t.copyWith(
      score: Score(
          bpm: b, unitSeconds: 30 / b, clef: s.clef, events: s.events, noteCount: s.noteCount, fifths: s.fifths),
    );
  }

  /// Writes the tune with a different key signature ([fifths] sharps, or
  /// flats below 0). The notes sound the same; only their spelling changes.
  static Tune setKeySignature(Tune t, int fifths) {
    final s = t.score;
    final f = fifths.clamp(-KeySignature.most, KeySignature.most);
    return t.copyWith(
      score: Score(
          bpm: s.bpm, unitSeconds: s.unitSeconds, clef: s.clef, events: s.events, noteCount: s.noteCount, fifths: f),
    );
  }

  /// Just bars [first] to [first] + [count] - 1 (counting from 0), moved to
  /// the start. A note tied on past the last of them ends there.
  static Score bars(Score s, int first, int count) {
    final from = first * bar, to = from + count * bar;
    final events = [
      for (final e in s.events)
        if (e.at >= from && e.at < to) e.copyWith(at: e.at - from),
    ];
    if (events.isNotEmpty && events.last.tie) events.add(events.removeLast().copyWith(tie: false));
    return _rebuild(s, events);
  }

  /// Index into [Score.events] where heard note [noteIndex] begins.
  static int? _eventOfNote(Score s, int noteIndex) {
    var n = -1;
    for (var i = 0; i < s.events.length; i++) {
      final e = s.events[i];
      if (e.isNote && (i == 0 || !s.events[i - 1].tie)) {
        n++;
        if (n == noteIndex) return i;
      }
    }
    return null;
  }

  static int _wholeBars(int units) => (units / bar).ceil() * bar;

  static Score _rebuild(Score base, List<ScoreEvent> events) {
    final probe = Score(bpm: base.bpm, unitSeconds: base.unitSeconds, clef: base.clef, events: events, noteCount: 0);
    return Score(
      bpm: base.bpm,
      unitSeconds: base.unitSeconds,
      clef: base.clef,
      events: events,
      noteCount: probe.pitches.length,
      fifths: base.fifths,
    );
  }

  static ScoreEvent _move(ScoreEvent e, int at) =>
      e.copyWith(at: at);
  static ScoreEvent _withMidi(ScoreEvent e, int midi) =>
      e.copyWith(midi: midi, confidence: 1);
  static ScoreEvent _withTie(ScoreEvent e, bool tie) =>
      e.copyWith(tie: tie);
}

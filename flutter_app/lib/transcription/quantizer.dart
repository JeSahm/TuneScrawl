import 'segmenter.dart';
import 'stats.dart';

enum Clef { treble, bass }

enum EventKind { note, rest }

/// One written symbol. Durations are in eighth notes ("units"); a 4/4 bar is 8.
class ScoreEvent {
  const ScoreEvent({
    required this.kind,
    required this.units,
    required this.at,
    this.midi,
    this.tie = false,
  });

  final EventKind kind;
  final int? midi;
  final int units;

  /// Position from the start of the piece, in units.
  final int at;

  /// True when this note continues into the next event.
  final bool tie;

  bool get isNote => kind == EventKind.note;
}

/// A transcribed melody in standard 4/4 notation.
class Score {
  const Score({
    required this.bpm,
    required this.unitSeconds,
    required this.clef,
    required this.events,
    required this.noteCount,
  });

  final int bpm;
  final double unitSeconds;
  final Clef clef;
  final List<ScoreEvent> events;

  /// Notes as heard, before ties split them across barlines.
  final int noteCount;

  int get totalUnits => events.isEmpty ? 0 : events.last.at + events.last.units;

  /// Pitches in order, one per heard note (tied pieces counted once).
  List<int> get pitches => [
        for (var i = 0; i < events.length; i++)
          if (events[i].isNote && (i == 0 || !events[i - 1].tie)) events[i].midi!,
      ];

  /// Written length of each heard note in units, ties joined.
  List<int> get durations {
    final out = <int>[];
    for (var i = 0; i < events.length; i++) {
      final e = events[i];
      if (!e.isNote) continue;
      if (i > 0 && events[i - 1].tie) {
        out[out.length - 1] += e.units;
      } else {
        out.add(e.units);
      }
    }
    return out;
  }
}

/// Fits notes to an eighth-note grid in 4/4. Ported from estimateBpm() and
/// quantize() in app/js/transcribe.js.
class Quantizer {
  static const int bar = 8;
  static const List<int> notePieces = [8, 6, 4, 3, 2, 1];
  static const List<int> restPieces = [8, 4, 2, 1];

  int estimateBpm(List<SungNote> notes) {
    double beat;
    if (notes.length > 1) {
      beat = median([
        for (var i = 0; i < notes.length - 1; i++) notes[i + 1].start - notes[i].start,
      ]);
    } else {
      beat = notes.first.end - notes.first.start;
    }
    var bpm = 60 / (beat < 0.05 ? 0.05 : beat);
    while (bpm > 160) {
      bpm /= 2;
    }
    while (bpm < 60) {
      bpm *= 2;
    }
    return bpm.round();
  }

  Score quantize(List<SungNote> notes) {
    final bpm = estimateBpm(notes);
    final unit = 30 / bpm;
    final t0 = notes.first.start;

    final onsets = [for (final n in notes) ((n.start - t0) / unit).round()];
    for (var i = 1; i < onsets.length; i++) {
      if (onsets[i] <= onsets[i - 1]) onsets[i] = onsets[i - 1] + 1;
    }

    final raw = <({EventKind kind, int? midi, int units})>[];
    for (var i = 0; i < notes.length; i++) {
      final n = notes[i];
      var len = ((n.end - n.start) / unit).round();
      if (len < 1) len = 1;
      if (i + 1 < notes.length) {
        final room = onsets[i + 1] - onsets[i];
        // A short breath between notes reads as legato, not as a rest.
        if (room - len <= 1) len = room;
        if (len > room) len = room;
        raw.add((kind: EventKind.note, midi: n.midi, units: len));
        if (room > len) raw.add((kind: EventKind.rest, midi: null, units: room - len));
      } else {
        raw.add((kind: EventKind.note, midi: n.midi, units: len));
      }
    }

    final used = raw.fold<int>(0, (s, r) => s + r.units);
    if (used % bar != 0) raw.add((kind: EventKind.rest, midi: null, units: bar - used % bar));

    // Split at barlines and into writable durations, tying split notes.
    final events = <ScoreEvent>[];
    var pos = 0;
    for (final r in raw) {
      var left = r.units;
      while (left > 0) {
        final room = bar - pos % bar;
        final take = left < room ? left : room;
        final pieces = r.kind == EventKind.rest ? restPieces : notePieces;
        final piece = pieces.firstWhere((p) => p <= take);
        left -= piece;
        events.add(ScoreEvent(
          kind: r.kind,
          midi: r.midi,
          units: piece,
          at: pos,
          tie: r.kind == EventKind.note && left > 0,
        ));
        pos += piece;
      }
    }

    final mid = median([for (final n in notes) n.midi.toDouble()]);
    return Score(
      bpm: bpm,
      unitSeconds: unit,
      clef: mid < 57 ? Clef.bass : Clef.treble,
      events: events,
      noteCount: notes.length,
    );
  }
}

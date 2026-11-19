import 'dart:math' as math;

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
    this.confidence = 1,
  });

  final EventKind kind;
  final int? midi;
  final int units;

  /// Position from the start of the piece, in units.
  final int at;

  /// True when this note continues into the next event.
  final bool tie;

  /// How sure the transcription is of this note, 0 to 1 (Story 6). A note
  /// the user has set by hand is certain.
  final double confidence;

  bool get isNote => kind == EventKind.note;

  ScoreEvent copyWith({int? midi, int? at, bool? tie, double? confidence}) => ScoreEvent(
        kind: kind,
        midi: midi ?? this.midi,
        units: units,
        at: at ?? this.at,
        tie: tie ?? this.tie,
        confidence: confidence ?? this.confidence,
      );
}

/// A transcribed melody in standard 4/4 notation.
class Score {
  const Score({
    required this.bpm,
    required this.unitSeconds,
    required this.clef,
    required this.events,
    required this.noteCount,
    this.fifths = 0,
  });

  final int bpm;

  /// The key signature it is written in: sharps above 0, flats below
  /// (see KeySignature). Spelling only; the pitches don't depend on it.
  final int fifths;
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

  /// How far a performer's tempo is followed on each gap that fits the grid.
  static const double follow = 0.3;

  Score quantize(List<SungNote> notes) {
    // The median gap gives the beat, but onsets are only known to the nearest
    // analysis frame, so refine it by least squares over all the gaps.
    final gaps = [for (var i = 0; i + 1 < notes.length; i++) notes[i + 1].start - notes[i].start];
    var unit = 30 / estimateBpm(notes);
    var gk = 0.0, kk = 0.0;
    for (final g in gaps) {
      final k = math.max(1, (g / unit).round());
      gk += g * k;
      kk += k * k;
    }
    if (kk > 0) unit = gk / kk;

    // Fit each gap on its own rather than every onset against one grid from
    // the start: then a slightly wrong tempo, or a performer drifting, cannot
    // add up over the phrase and shift later notes.
    final onsets = [0];
    final units = <double>[];
    final misfit = <double>[];
    var local = unit;
    gk = 0;
    kk = 0;
    for (final g in gaps) {
      units.add(local);
      final beats = g / local;
      final k = math.max(1, beats.round());
      onsets.add(onsets.last + k);
      gk += g * k;
      kk += k * k;
      misfit.add((beats - k).abs());
      if (misfit.last < 0.25) local += follow * (g / k - local);
    }
    units.add(local);

    // A note is only as sure as its pitch and the gaps either side of it: a
    // gap halfway between two lengths could have been written either way.
    final confidence = [
      for (var i = 0; i < notes.length; i++)
        math.min(
          notes[i].confidence,
          _rhythmConfidence(math.max(i > 0 ? misfit[i - 1] : 0, i < misfit.length ? misfit[i] : 0)),
        ),
    ];
    final bpm = (kk > 0 ? 30 * kk / gk : 30 / unit).round().clamp(40, 200);
    unit = 30 / bpm;

    final raw = <({EventKind kind, int? midi, int units, double confidence})>[];
    for (var i = 0; i < notes.length; i++) {
      final n = notes[i];
      var len = ((n.end - n.start) / units[i]).round();
      if (len < 1) len = 1;
      if (i + 1 < notes.length) {
        final room = onsets[i + 1] - onsets[i];
        // A short breath between notes reads as legato, not as a rest.
        if (room - len <= 1) len = room;
        if (len > room) len = room;
        raw.add((kind: EventKind.note, midi: n.midi, units: len, confidence: confidence[i]));
        if (room > len) raw.add((kind: EventKind.rest, midi: null, units: room - len, confidence: 1.0));
      } else {
        raw.add((kind: EventKind.note, midi: n.midi, units: len, confidence: confidence[i]));
      }
    }

    final used = raw.fold<int>(0, (s, r) => s + r.units);
    if (used % bar != 0) raw.add((kind: EventKind.rest, midi: null, units: bar - used % bar, confidence: 1.0));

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
          confidence: r.confidence,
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

  /// 1 while a gap fits the grid closely; falling to 0.3 when it sits
  /// halfway between two lengths. Never 0: the nearer length is still the
  /// likelier one.
  static double _rhythmConfidence(double misfit) => 1 - 0.7 * ((misfit - 0.2) / 0.25).clamp(0.0, 1.0);
}

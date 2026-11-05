import 'pitch_frame.dart';
import 'stats.dart';

/// A detected note in seconds, before it is fitted to a rhythm grid.
class SungNote {
  SungNote(this.start, this.end, this.midi, {this.reattack = false, this.confidence = 1});

  final double start;
  double end;
  final int midi;
  final bool reattack;

  /// How sure the pitch is, 0 to 1. See [Segmenter.pitchConfidence].
  double confidence;
}

/// Turns pitch frames into notes. Smoothing absorbs vibrato and breath, a
/// sustained pitch change starts a new note, and a dip in loudness followed
/// by a swell starts a new note even at the same pitch.
/// Ported from segment() in app/js/transcribe.js.
class Segmenter {
  static const double minNoteSec = 0.07;
  static const int gapFrames = 3;
  static const int changeFrames = 3;
  static const double changeSemitones = 0.75;
  static const double dipRatio = 0.45;
  static const double swellRatio = 0.7;
  static const double onsetRatio = 1.6;
  static const double minAttackSpacing = 0.1;
  static const double attackLookback = 0.1;

  /// Quietest frame in the [attackLookback] seconds before index [i], after
  /// index [from]. Measured in time, not frames: the live microphone's timer
  /// stalls, and a fixed count of frames would then reach back past the
  /// note's own start into the breath before it.
  static double _quietest(List<PitchFrame> frames, int i, int from) {
    var q = double.infinity;
    for (var k = i - 1; k > from && frames[k].t >= frames[i].t - attackLookback; k--) {
      if (frames[k].rms < q) q = frames[k].rms;
    }
    return q;
  }

  /// How sure a note's pitch is, from the smoothed pitches [ms] heard during
  /// it and their mean [clarity]: the lowest of three checks, so the flag
  /// always has one plain reason behind it. A note sitting between two
  /// semitones, wobbling, or barely pitched at all is a guess.
  static double pitchConfidence(List<double> ms, double clarity) {
    final mid = median(ms);
    final between = (mid - mid.round()).abs();
    final wobble = median([for (final m in ms) (m - mid).abs()]);
    double fall(double v, double good, double bad) => (1 - (v - good) / (bad - good)).clamp(0.0, 1.0);
    return [
      fall(between, 0.25, 0.45),
      fall(wobble, 0.3, 0.7),
      fall(-clarity, -0.85, -0.6),
    ].reduce((a, b) => a < b ? a : b);
  }

  List<SungNote> segment(List<PitchFrame> frames) {
    final smooth = List<double?>.generate(frames.length, (i) {
      if (frames[i].midi == null) return null;
      final w = <double>[];
      for (var k = i - 2; k <= i + 2; k++) {
        if (k >= 0 && k < frames.length && frames[k].midi != null) w.add(frames[k].midi!);
      }
      return median(w);
    });

    final notes = <SungNote>[];
    _Current? cur;
    var pending = <_Pending>[];
    var gap = 0;

    void close(double endT) {
      final c = cur;
      if (c != null && endT - c.start >= minNoteSec) {
        final clear = [
          for (var k = c.startIndex; k < frames.length && frames[k].t < endT; k++)
            if (frames[k].voiced) frames[k].clarity,
        ];
        final clarity = clear.isEmpty ? 0.0 : clear.reduce((a, b) => a + b) / clear.length;
        notes.add(SungNote(c.start, endT, median(c.ms).round(),
            reattack: c.reattack, confidence: pitchConfidence(c.ms, clarity)));
      }
      cur = null;
      pending = [];
    }

    for (var i = 0; i < frames.length; i++) {
      final t = frames[i].t;
      final m = smooth[i];
      final a = frames[i].rms;

      final c = cur;
      if (c != null) {
        // A struck or plucked note that is played again: the sound jumps up
        // without first going quiet. Ignored early in a note, so a note's own
        // fade-in never splits it.
        final attack = m != null &&
            t - c.start >= minAttackSpacing &&
            a >= onsetRatio * _quietest(frames, i, c.startIndex);
        if (a < dipRatio * c.peak) {
          c.dip = true;
        } else if ((c.dip || attack) && m != null && a > swellRatio * c.peak) {
          close(t);
          cur = _Current(t, i, [m], a, reattack: true);
          gap = 0;
          continue;
        }
        c.peak = (c.peak * 0.97) > a ? c.peak * 0.97 : a;
      }

      if (m == null) {
        gap++;
        if (cur != null && gap == gapFrames) close(frames[i - gapFrames + 1].t);
        continue;
      }
      gap = 0;
      final now = cur;
      if (now == null) {
        cur = _Current(t, i, [m], a);
        continue;
      }
      final recent = now.ms.length > 8 ? now.ms.sublist(now.ms.length - 8) : now.ms;
      final ref = median(recent);
      if ((m - ref).abs() > changeSemitones) {
        pending.add(_Pending(t, i, m));
        if (pending.length >= changeFrames) {
          final first = pending.first;
          final ms = pending.map((p) => p.m).toList();
          close(first.t);
          cur = _Current(first.t, first.i, ms, a);
        }
      } else {
        for (final p in pending) {
          now.ms.add(p.m);
        }
        pending = [];
        now.ms.add(m);
      }
    }
    if (cur != null && frames.isNotEmpty) close(frames.last.t + 0.03);

    // Rejoin a note that was split by a tiny break at the same pitch.
    final out = <SungNote>[];
    for (final n in notes) {
      final prev = out.isEmpty ? null : out.last;
      if (prev != null && !n.reattack && prev.midi == n.midi && n.start - prev.end < 0.06) {
        prev.end = n.end;
        if (n.confidence < prev.confidence) prev.confidence = n.confidence;
      } else {
        out.add(SungNote(n.start, n.end, n.midi, reattack: n.reattack, confidence: n.confidence));
      }
    }
    return out;
  }
}

class _Current {
  _Current(this.start, this.startIndex, this.ms, this.peak, {this.reattack = false});
  final double start;

  /// Index of the note's first frame.
  final int startIndex;
  final List<double> ms;
  double peak;
  bool dip = false;
  final bool reattack;
}

class _Pending {
  _Pending(this.t, this.i, this.m);
  final double t;
  final int i;
  final double m;
}

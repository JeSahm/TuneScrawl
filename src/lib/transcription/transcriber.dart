import 'dart:typed_data';

import 'confidence.dart';
import 'pitch_detector.dart';
import 'pitch_frame.dart';
import 'quantizer.dart';
import 'reliability.dart';
import 'segmenter.dart';

export 'confidence.dart' show Confidence, Sureness;
export 'key_finder.dart' show KeyFinder, MusicKey;
export 'key_signature.dart' show KeySignature, Spelling;
export 'quantizer.dart' show Clef, EventKind, Score, ScoreEvent;
export 'reliability.dart' show UnreliableReason;

/// The outcome of a take: notation, or a clear "couldn't do it".
sealed class Transcription {
  const Transcription();
}

class Transcribed extends Transcription {
  const Transcribed(this.score);
  final Score score;
}

class Unreliable extends Transcription {
  const Unreliable(this.reason);
  final UnreliableReason reason;
}

/// Turns a hummed, sung or played take into notation. The same pipeline runs
/// for every source, so there is deliberately no way to say which instrument
/// was used.
class Transcriber {
  Transcriber({PitchDetector? detector}) : _detector = detector ?? PitchDetector();

  static const double hopSeconds = 0.03;

  final PitchDetector _detector;
  final _reliability = ReliabilityCheck();
  final _segmenter = Segmenter();
  final _quantizer = Quantizer();

  /// Analyses one window. The microphone calls this live, every [hopSeconds].
  PitchFrame analyse(Float32List window, double sampleRate, double t) {
    final r = _detector.detect(window, sampleRate);
    return PitchFrame(
      t: t,
      midi: r.voiced ? PitchDetector.toMidi(r.frequency) : null,
      rms: r.rms,
      clarity: r.clarity,
    );
  }

  /// Splits a whole recording into overlapping windows and analyses each.
  List<PitchFrame> framesFromSamples(Float32List samples, double sampleRate) {
    final hop = (hopSeconds * sampleRate).round();
    const size = PitchDetector.bufferSize;
    return [
      for (var start = 0; start + size <= samples.length; start += hop)
        analyse(Float32List.sublistView(samples, start, start + size), sampleRate, start / sampleRate),
    ];
  }

  Transcription fromSamples(Float32List samples, double sampleRate) =>
      fromFrames(framesFromSamples(samples, sampleRate));

  Transcription fromFrames(List<PitchFrame> frames) {
    final problem = _reliability.judge(frames);
    if (problem != null) return Unreliable(problem);
    final notes = _segmenter.segment(frames);
    if (notes.isEmpty) return const Unreliable(UnreliableReason.noNotes);
    final score = _quantizer.quantize(notes);
    // Story 6: a take that is mostly guesses is refused, not shown as finished.
    if (Confidence.overall(score) < Confidence.minOverall) return const Unreliable(UnreliableReason.mostlyUnclear);
    return Transcribed(score);
  }
}

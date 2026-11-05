import 'pitch_detector.dart';
import 'pitch_frame.dart';
import 'stats.dart';

/// Why a take couldn't be transcribed with confidence.
enum UnreliableReason {
  /// Nothing loud enough to analyse.
  tooQuiet,

  /// Sound was there, but too little of it had one clear pitch
  /// (noise, several notes at once, a busy room).
  noClearPitch,

  /// A pitch was found but kept jumping around, so the notes would be guesses.
  unstablePitch,

  /// Nothing long enough to count as a note.
  noNotes,

  /// Notes were found, but most of them are guesses (Story 6).
  mostlyUnclear,
}

/// Decides whether a take can be trusted before any notation is shown.
/// The thresholds are pinned by test/transcription/transcriber_test.dart.
class ReliabilityCheck {
  /// Minimum sounding time, in frames, before judging anything.
  static const int minSoundingFrames = 10;

  /// Share of sounding frames that must carry a pitch.
  static const double minVoicedShare = 0.5;

  /// Median clarity of the pitched frames.
  static const double minClarity = 0.75;

  /// Share of frame-to-frame steps allowed to leap more than [leapSemitones].
  static const double maxLeapShare = 0.25;
  static const double leapSemitones = 1.5;

  UnreliableReason? judge(List<PitchFrame> frames) {
    final sounding = [
      for (final f in frames)
        if (f.rms >= PitchDetector.silenceRms) f,
    ];
    if (sounding.length < minSoundingFrames) return UnreliableReason.tooQuiet;

    final voiced = [
      for (final f in sounding)
        if (f.voiced) f,
    ];
    if (voiced.length < minVoicedShare * sounding.length) return UnreliableReason.noClearPitch;
    if (median([for (final f in voiced) f.clarity]) < minClarity) {
      return UnreliableReason.noClearPitch;
    }

    var steps = 0, leaps = 0;
    for (var i = 1; i < frames.length; i++) {
      final a = frames[i - 1].midi, b = frames[i].midi;
      if (a == null || b == null) continue;
      steps++;
      if ((a - b).abs() > leapSemitones) leaps++;
    }
    if (steps > 0 && leaps > maxLeapShare * steps) return UnreliableReason.unstablePitch;
    return null;
  }
}

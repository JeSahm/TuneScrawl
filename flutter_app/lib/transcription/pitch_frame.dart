/// One analysis window of audio: when it was, what pitch was heard (if any),
/// how loud it was, and how clearly periodic it was.
class PitchFrame {
  const PitchFrame({
    required this.t,
    required this.midi,
    required this.rms,
    required this.clarity,
  });

  /// Seconds since the recording started.
  final double t;

  /// Detected pitch as a fractional MIDI note number, or null if unvoiced.
  final double? midi;

  /// Root-mean-square loudness of the window, 0..1.
  final double rms;

  /// 1 minus the YIN dip at the chosen period: near 1 for a clean single
  /// pitch, 0 when no pitch was found.
  final double clarity;

  bool get voiced => midi != null;
}

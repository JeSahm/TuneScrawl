import '../transcription/pitch_frame.dart';
import '../transcription/transcriber.dart';
import 'recorder_stub.dart' if (dart.library.js_interop) 'recorder_web.dart' as platform;

/// Why the microphone couldn't start.
enum MicProblem { permissionDenied, noMicrophone, unavailable }

class MicException implements Exception {
  const MicException(this.problem, [this.detail = '']);
  final MicProblem problem;
  final String detail;

  @override
  String toString() => 'MicException($problem, $detail)';
}

/// Live pitch frames from the microphone. Audio is analysed on the device
/// as it arrives and is never sent anywhere.
abstract class Recorder {
  /// Starts listening. The stream emits one frame every
  /// [Transcriber.hopSeconds], or a [MicException] error if the
  /// microphone can't be opened.
  Stream<PitchFrame> start();

  Future<void> stop();

  /// The microphone recorder for the current platform.
  factory Recorder.microphone(Transcriber transcriber) => platform.createRecorder(transcriber);
}

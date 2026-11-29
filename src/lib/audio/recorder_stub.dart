import '../transcription/pitch_frame.dart';
import '../transcription/transcriber.dart';
import 'recorder.dart';

/// Used where there is no browser microphone, such as `flutter test`.
Recorder createRecorder(Transcriber transcriber) => _NoMicrophone();

class _NoMicrophone implements Recorder {
  @override
  Stream<PitchFrame> start() => Stream.error(const MicException(MicProblem.unavailable));

  @override
  Future<void> stop() async {}
}

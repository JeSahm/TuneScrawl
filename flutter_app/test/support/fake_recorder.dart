import 'dart:async';

import 'package:tunescrawl/audio/recorder.dart';
import 'package:tunescrawl/transcription/pitch_frame.dart';

/// Plays back pre-computed frames as if they came from the microphone.
class FakeRecorder implements Recorder {
  FakeRecorder(this.frames, {this.error});

  final List<PitchFrame> frames;
  final MicException? error;
  int starts = 0;
  int stops = 0;

  @override
  Stream<PitchFrame> start() {
    starts++;
    if (error != null) return Stream.error(error!);
    return Stream.fromIterable(frames);
  }

  @override
  Future<void> stop() async => stops++;
}

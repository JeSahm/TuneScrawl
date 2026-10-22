import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../transcription/pitch_detector.dart';
import '../transcription/pitch_frame.dart';
import '../transcription/transcriber.dart';
import 'recorder.dart';

Recorder createRecorder(Transcriber transcriber) => _BrowserMicrophone(transcriber);

/// Reads the microphone through the browser's own Web Audio API and analyses
/// it in place. Ported from startRecording() and sample() in app/js/main.js.
class _BrowserMicrophone implements Recorder {
  _BrowserMicrophone(this._transcriber);

  final Transcriber _transcriber;
  StreamController<PitchFrame>? _out;
  web.MediaStream? _stream;
  web.AudioContext? _ctx;
  Timer? _timer;

  @override
  Stream<PitchFrame> start() {
    final out = StreamController<PitchFrame>();
    _out = out;
    _open(out);
    return out.stream;
  }

  Future<void> _open(StreamController<PitchFrame> out) async {
    try {
      // Raw audio: echo cancellation and noise suppression smear pitch.
      final constraints = web.MediaStreamConstraints(
        audio: {'echoCancellation': false, 'noiseSuppression': false, 'autoGainControl': false}.jsify()!,
      );
      _stream = await web.window.navigator.mediaDevices.getUserMedia(constraints).toDart;
    } catch (e) {
      final text = e.toString();
      out.addError(MicException(
        text.contains('NotAllowed') || text.contains('Permission')
            ? MicProblem.permissionDenied
            : text.contains('NotFound')
                ? MicProblem.noMicrophone
                : MicProblem.unavailable,
        text,
      ));
      await out.close();
      return;
    }

    final ctx = web.AudioContext();
    _ctx = ctx;
    await ctx.resume().toDart;
    final analyser = ctx.createAnalyser()..fftSize = PitchDetector.bufferSize;
    ctx.createMediaStreamSource(_stream!).connect(analyser);
    final buffer = Float32List(PitchDetector.bufferSize).toJS;
    final t0 = ctx.currentTime;

    _timer = Timer.periodic(
      Duration(milliseconds: (Transcriber.hopSeconds * 1000).round()),
      (_) {
        analyser.getFloatTimeDomainData(buffer);
        out.add(_transcriber.analyse(buffer.toDart, ctx.sampleRate, ctx.currentTime - t0));
      },
    );
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    final tracks = _stream?.getTracks().toDart ?? const <web.MediaStreamTrack>[];
    for (final track in tracks) {
      track.stop();
    }
    _stream = null;
    await _ctx?.close().toDart;
    _ctx = null;
    await _out?.close();
    _out = null;
  }
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../audio/recorder.dart';
import '../transcription/pitch_frame.dart';
import '../transcription/transcriber.dart';
import 'palette.dart';
import 'staff_painter.dart';

/// Messages shown instead of notation when a take can't be trusted.
/// Story 3's negative case: say so plainly and ask for one clear source.
const Map<UnreliableReason, String> unreliableMessages = {
  UnreliableReason.tooQuiet:
      'Nothing was loud enough to hear. Move closer to the microphone, then record again.',
  UnreliableReason.noClearPitch:
      'This take didn’t have one clear melody, so no notes were written. Try again with a '
          'single voice or instrument, one note at a time.',
  UnreliableReason.unstablePitch:
      'The pitch kept jumping in this take, so the notes would be guesses. Try again with a '
          'single voice or instrument in a quieter spot.',
  UnreliableReason.noNotes:
      'No notes were long enough to write down. Record again and hold each note a little longer.',
};

const Map<MicProblem, String> micMessages = {
  MicProblem.permissionDenied:
      'TuneScrawl needs your microphone to hear your idea. Allow microphone access in your '
          'browser, then press record again.',
  MicProblem.noMicrophone: 'No microphone was found. Connect one, then press record again.',
  MicProblem.unavailable:
      'The microphone couldn’t start. Close other apps that might be using it, then press record again.',
};

enum _Phase { idle, recording, transcribed, unreliable, micError }

/// The one screen for Story 3: record, stop, see the notes or a clear reason
/// why there aren't any. There is no instrument picker on purpose.
class RecordScreen extends StatefulWidget {
  const RecordScreen({super.key, required this.recorder, required this.transcriber});

  final Recorder recorder;
  final Transcriber transcriber;

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  _Phase _phase = _Phase.idle;
  final List<PitchFrame> _frames = [];
  StreamSubscription<PitchFrame>? _sub;
  Score? _score;
  String _message = '';
  double _elapsed = 0;

  Future<void> _start() async {
    _frames.clear();
    setState(() {
      _phase = _Phase.recording;
      _score = null;
      _elapsed = 0;
    });
    _sub = widget.recorder.start().listen(
      (f) {
        _frames.add(f);
        if (f.t.floor() != _elapsed.floor()) setState(() => _elapsed = f.t);
        _elapsed = f.t;
      },
      onError: (Object e) {
        _sub?.cancel();
        setState(() {
          _phase = _Phase.micError;
          _message = micMessages[e is MicException ? e.problem : MicProblem.unavailable]!;
        });
      },
    );
  }

  Future<void> _stop() async {
    // Not awaited: once the stream has finished, its cancel future may never
    // complete, and the frames collected so far are all that's needed.
    unawaited(_sub?.cancel());
    _sub = null;
    await widget.recorder.stop();
    final result = widget.transcriber.fromFrames(List.of(_frames));
    setState(() {
      switch (result) {
        case Transcribed(:final score):
          _phase = _Phase.transcribed;
          _score = score;
        case Unreliable(:final reason):
          _phase = _Phase.unreliable;
          _message = unreliableMessages[reason]!;
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  static String _clock(double s) => '${s ~/ 60}:${(s % 60).floor().toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    final recording = _phase == _Phase.recording;
    final s = _score;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
          children: [
            Text('TuneScrawl', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: c.ink)),
            const SizedBox(height: 28),
            Text(
              s == null ? 'Got a tune in your head? Hum it.' : '${s.noteCount} notes, about ${s.bpm} beats a minute',
              style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w500, color: c.ink, letterSpacing: -0.5),
            ),
            const SizedBox(height: 20),
            _Sheet(score: s, listening: recording),
            const SizedBox(height: 20),
            if (_phase == _Phase.unreliable || _phase == _Phase.micError) ...[
              _Notice(
                title: _phase == _Phase.unreliable ? 'No notes written for this take' : 'Microphone problem',
                message: _message,
              ),
              const SizedBox(height: 20),
            ],
            Row(
              children: [
                _RecordButton(recording: recording, onPressed: recording ? _stop : _start),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        recording
                            ? 'Recording ${_clock(_elapsed)}'
                            : s == null
                                ? 'Record an idea'
                                : 'Record another idea',
                        style: text.titleLarge?.copyWith(color: c.ink, fontWeight: FontWeight.w500),
                      ),
                      Text(
                        recording
                            ? 'Press stop when you’re done to see the notes.'
                            : 'Hum, sing, or play one note at a time. There’s nothing to set up.',
                        style: text.bodyMedium?.copyWith(color: c.inkSoft),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.score, required this.listening});

  final Score? score;
  final bool listening;

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    final s = score;
    final label = s == null
        ? (listening ? 'Staff, listening' : 'Empty staff')
        : 'Sheet music, ${s.noteCount} notes in ${s.clef.name} clef';
    return Container(
      decoration: BoxDecoration(
        color: c.sheet,
        border: Border.all(color: c.hair),
        borderRadius: BorderRadius.circular(4),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final width = StaffPainter.widthFor(s).clamp(box.maxWidth, double.infinity);
          return Stack(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Semantics(
                  label: label,
                  image: true,
                  child: CustomPaint(
                    size: Size(width, StaffPainter.height),
                    painter: StaffPainter(score: s, ink: c.ink, inkSoft: c.inkSoft, rule: c.rule),
                  ),
                ),
              ),
              if (s == null)
                Positioned(
                  left: 92,
                  bottom: 14,
                  child: Text(
                    listening ? 'Listening…' : 'Your notes will be written here.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.inkSoft),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.title, required this.message});

  final String title, message;

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        decoration: BoxDecoration(
          color: c.sheet,
          border: Border(left: BorderSide(color: c.record, width: 3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: text.titleSmall?.copyWith(color: c.ink, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(message, style: text.bodyMedium?.copyWith(color: c.ink)),
          ],
        ),
      ),
    );
  }
}

class _RecordButton extends StatelessWidget {
  const _RecordButton({required this.recording, required this.onPressed});

  final bool recording;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    return Semantics(
      container: true,
      button: true,
      label: recording ? 'Stop and write it down' : 'Record an idea',
      onTap: onPressed,
      excludeSemantics: true,
      child: Material(
        color: c.record,
        shape: const CircleBorder(),
        child: InkWell(
          key: const Key('record-button'),
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 76,
            height: 76,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: recording ? 24 : 26,
                height: recording ? 24 : 26,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(recording ? 4 : 13),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

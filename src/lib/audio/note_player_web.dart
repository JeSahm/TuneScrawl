import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;

import 'package:web/web.dart' as web;

import 'note_player.dart';
import 'playback_plan.dart';

NotePlayer createDevicePlayer() => _WebAudioPlayer();

/// Sounds the notes with the browser's own oscillators. Ported from
/// playNotes() in app/js/main.js.
class _WebAudioPlayer implements NotePlayer {
  web.AudioContext? _ctx;
  final List<Timer> _timers = [];
  StreamController<int>? _out;

  @override
  Stream<int> play(PlaybackPlan plan) {
    unawaited(_teardown()?.close());
    final out = StreamController<int>();
    _out = out;
    final ctx = web.AudioContext();
    _ctx = ctx;
    final master = ctx.createGain()..gain.value = 0.22;
    master.connect(ctx.destination);
    const lead = 0.12;
    final t0 = ctx.currentTime + lead;

    for (final n in plan.notes) {
      final t = t0 + n.start;
      final len = n.seconds * 0.92;
      final osc = ctx.createOscillator()
        ..type = 'triangle'
        ..frequency.value = 440 * math.pow(2, (n.midi - 69) / 12).toDouble();
      final g = ctx.createGain();
      g.gain
        ..setValueAtTime(0, t)
        ..linearRampToValueAtTime(1, t + 0.015)
        ..exponentialRampToValueAtTime(0.5, t + 0.2)
        ..setValueAtTime(0.5, t + math.max(0.2, len - 0.06))
        ..exponentialRampToValueAtTime(0.001, t + len);
      osc.connect(g);
      g.connect(master);
      osc.start(t);
      osc.stop(t + len + 0.02);
      _timers.add(Timer(Duration(milliseconds: ((lead + n.start) * 1000).round()), () => out.add(n.eventIndex)));
    }
    _timers.add(Timer(Duration(milliseconds: ((lead + plan.totalSeconds + 0.2) * 1000).round()), stop));
    return out.stream;
  }

  /// Takes the current playback apart synchronously and returns its stream to
  /// close. Synchronous on purpose: [play] calls this first, and an async stop
  /// would finish later and drop the stream [play] just created.
  StreamController<int>? _teardown() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    final ctx = _ctx;
    _ctx = null;
    if (ctx != null) unawaited(ctx.close().toDart.catchError((Object _) => null));
    final out = _out;
    _out = null;
    return out;
  }

  @override
  Future<void> stop() async => _teardown()?.close();
}

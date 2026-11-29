import 'dart:async';

import 'note_player.dart';
import 'playback_plan.dart';

NotePlayer createDevicePlayer() => _TimedPlayer();

/// Outside a browser: no sound, but the same timing, so highlighting works.
class _TimedPlayer implements NotePlayer {
  final List<Timer> _timers = [];
  StreamController<int>? _out;

  @override
  Stream<int> play(PlaybackPlan plan) {
    unawaited(_teardown()?.close());
    final out = StreamController<int>();
    _out = out;
    for (final n in plan.notes) {
      _timers.add(Timer(Duration(milliseconds: (n.start * 1000).round()), () => out.add(n.eventIndex)));
    }
    _timers.add(Timer(Duration(milliseconds: (plan.totalSeconds * 1000).round()), stop));
    return out.stream;
  }

  /// Synchronous for the same reason as the web player's _teardown.
  StreamController<int>? _teardown() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    final out = _out;
    _out = null;
    return out;
  }

  @override
  Future<void> stop() async => _teardown()?.close();
}

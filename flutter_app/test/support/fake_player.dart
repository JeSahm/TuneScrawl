import 'dart:async';

import 'package:tunescrawl/audio/note_player.dart';
import 'package:tunescrawl/audio/playback_plan.dart';

/// Records what it was asked to play instead of making sound. The test
/// decides when each note "sounds" with [sound] and when playback ends with
/// [finish].
class FakePlayer implements NotePlayer {
  final List<PlaybackPlan> plans = [];
  StreamController<int>? _out;
  int stops = 0;

  @override
  Stream<int> play(PlaybackPlan plan) {
    plans.add(plan);
    final out = StreamController<int>();
    _out = out;
    return out.stream;
  }

  void sound(int noteInPlan) => _out?.add(plans.last.notes[noteInPlan].eventIndex);

  Future<void> finish() async {
    await _out?.close();
    _out = null;
  }

  @override
  Future<void> stop() async {
    stops++;
    await finish();
  }
}

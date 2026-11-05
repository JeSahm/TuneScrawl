import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/audio/note_player.dart';
import 'package:tunescrawl/audio/playback_plan.dart';

/// Outside a browser, NotePlayer.device() is the silent player, which shares
/// its start/stop handling with the Web Audio one.
void main() {
  const plan = PlaybackPlan([
    PlannedNote(midi: 60, start: 0, seconds: 0.05, eventIndex: 0),
    PlannedNote(midi: 62, start: 0.05, seconds: 0.05, eventIndex: 1),
  ], 0.1);

  test('playback reports each note, then ends by itself', () async {
    final player = NotePlayer.device();
    final heard = await player.play(plan).toList().timeout(const Duration(seconds: 2));
    expect(heard, [0, 1]);
  });

  test('playing again replaces the first playback, and the second still ends', () async {
    // Regression: play() used to start an async stop() that finished after the
    // new playback began and dropped it, so the second playback never ended
    // and the button stayed on "Stop".
    final player = NotePlayer.device();
    final first = player.play(plan).toList();
    final second = player.play(plan).toList();
    expect(await first.timeout(const Duration(seconds: 2)), isEmpty);
    expect(await second.timeout(const Duration(seconds: 2)), [0, 1]);
  });

  test('stop ends playback straight away', () async {
    final player = NotePlayer.device();
    final heard = player.play(const PlaybackPlan([
      PlannedNote(midi: 60, start: 5, seconds: 1, eventIndex: 0),
    ], 6)).toList();
    await player.stop();
    expect(await heard.timeout(const Duration(seconds: 1)), isEmpty);
  });
}

import 'note_player_stub.dart' if (dart.library.js_interop) 'note_player_web.dart' as platform;
import 'playback_plan.dart';

/// Plays written notes aloud, on the device.
abstract class NotePlayer {
  /// Starts playing. The stream emits each note's [PlannedNote.eventIndex]
  /// as it sounds, and closes when playback ends or [stop] is called.
  Stream<int> play(PlaybackPlan plan);

  Future<void> stop();

  /// Web Audio in the browser; silent elsewhere.
  factory NotePlayer.device() => platform.createDevicePlayer();
}

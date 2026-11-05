import '../transcription/transcriber.dart';

/// One sound to make: [midi] from [start] for [seconds]. [eventIndex] is the
/// first [Score.events] entry it covers, so the staff can highlight it.
class PlannedNote {
  const PlannedNote({required this.midi, required this.start, required this.seconds, required this.eventIndex});

  final int midi;
  final double start;
  final double seconds;
  final int eventIndex;

  @override
  String toString() => 'PlannedNote($midi @ ${start.toStringAsFixed(2)}s for ${seconds.toStringAsFixed(2)}s)';
}

/// What playback sounds: exactly the written notes, at the written tempo.
/// Tied pieces sound as one note; rests are silence.
class PlaybackPlan {
  const PlaybackPlan(this.notes, this.totalSeconds);

  final List<PlannedNote> notes;
  final double totalSeconds;

  factory PlaybackPlan.of(Score s) {
    final notes = <PlannedNote>[];
    final evs = s.events;
    for (var i = 0; i < evs.length; i++) {
      final e = evs[i];
      if (!e.isNote || (i > 0 && evs[i - 1].tie)) continue;
      var units = e.units;
      for (var j = i; evs[j].tie && j + 1 < evs.length; j++) {
        units += evs[j + 1].units;
      }
      notes.add(PlannedNote(
        midi: e.midi!,
        start: e.at * s.unitSeconds,
        seconds: units * s.unitSeconds,
        eventIndex: i,
      ));
    }
    return PlaybackPlan(notes, s.totalUnits * s.unitSeconds);
  }
}

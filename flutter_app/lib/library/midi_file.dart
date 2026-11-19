import 'dart:typed_data';

import '../audio/playback_plan.dart';
import '../transcription/transcriber.dart';
import 'music_xml.dart';
import 'tune.dart';

/// Writes a tune as a Standard MIDI File, which any music app, DAW or
/// keyboard can play or import. It holds exactly what playback sounds.
class MidiFile {
  static const int ticksPerQuarter = 480;
  static const int ticksPerUnit = ticksPerQuarter ~/ 2;

  static String fileName(Tune t) => MusicXml.fileName(t).replaceFirst(RegExp(r'\.musicxml$'), '.mid');

  static Uint8List of(Tune t) {
    final s = t.score;
    final events = <(int tick, List<int> bytes)>[];
    final name = t.name.codeUnits.map((c) => c < 128 ? c : 0x3F).toList();
    events
      ..add((0, [0xFF, 0x03, ..._vlq(name.length), ...name]))
      ..add((0, [0xFF, 0x58, 0x04, 4, 2, 24, 8])) // 4/4
      ..add((0, [0xFF, 0x51, 0x03, ..._be((60000000 / s.bpm).round(), 3)]))
      // Key signature: sharps (or flats, below 0) and whether the tune sounds minor.
      ..addAll([
        if (s.fifths != 0) (0, [0xFF, 0x59, 0x02, s.fifths & 0xFF, KeyFinder.of(s)?.major == false ? 1 : 0]),
      ])
      ..add((0, [0xC0, 0])); // piano
    for (final n in PlaybackPlan.of(s).notes) {
      final on = (n.start / s.unitSeconds).round() * ticksPerUnit;
      final off = on + (n.seconds / s.unitSeconds).round() * ticksPerUnit;
      events
        ..add((on, [0x90, n.midi, 80]))
        ..add((off, [0x80, n.midi, 0]));
    }
    // Note-offs before note-ons at the same moment, so repeated notes sound.
    events.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : (a.$2[0] == 0x80 ? -1 : 0) - (b.$2[0] == 0x80 ? -1 : 0));

    final track = <int>[];
    var last = 0;
    for (final (tick, bytes) in events) {
      track
        ..addAll(_vlq(tick - last))
        ..addAll(bytes);
      last = tick;
    }
    track.addAll([0, 0xFF, 0x2F, 0]);

    return Uint8List.fromList([
      ...'MThd'.codeUnits, ..._be(6, 4), ..._be(0, 2), ..._be(1, 2), ..._be(ticksPerQuarter, 2),
      ...'MTrk'.codeUnits, ..._be(track.length, 4), ...track,
    ]);
  }

  static List<int> _be(int v, int bytes) => [for (var i = bytes - 1; i >= 0; i--) (v >> (8 * i)) & 0xFF];

  /// MIDI's variable-length number: 7 bits a byte, high bit set on all but the last.
  static List<int> _vlq(int v) {
    final out = [v & 0x7F];
    for (v >>= 7; v > 0; v >>= 7) {
      out.insert(0, (v & 0x7F) | 0x80);
    }
    return out;
  }
}

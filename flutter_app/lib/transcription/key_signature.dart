import 'key_finder.dart';
import 'quantizer.dart';

/// How a note is written: a letter (0 = C … 6 = B), raised or lowered by
/// [alter] (1 = sharp, -1 = flat, 0 = natural), on a staff position.
class Spelling {
  const Spelling(this.letter, this.alter, this.octave);
  final int letter, alter, octave;

  /// Staff position counting letters up from C0, so one per line or space.
  int get diatonic => octave * 7 + letter;

  String get step => KeySignature.letters[letter];

  /// e.g. "C", "F#" or "Bb".
  String get name => step + (alter > 0 ? '#' : alter < 0 ? 'b' : '');
}

/// A key signature: the sharps or flats written once after the clef,
/// counted as [Score.fifths] (2 = two sharps, -3 = three flats). It only
/// changes how notes are written, never how they sound.
class KeySignature {
  static const int most = 7;
  static const letters = ['C', 'D', 'E', 'F', 'G', 'A', 'B'];
  static const _natural = [0, 2, 4, 5, 7, 9, 11];

  /// Letters in the order sharps and flats are added to a signature.
  static const sharpOrder = [3, 0, 4, 1, 5, 2, 6]; // F C G D A E B
  static const flatOrder = [6, 2, 5, 1, 4, 0, 3]; // B E A D G C F

  static const _majors = ['Cb', 'Gb', 'Db', 'Ab', 'Eb', 'Bb', 'F', 'C', 'G', 'D', 'A', 'E', 'B', 'F#', 'C#'];
  static const _minors = ['Ab', 'Eb', 'Bb', 'F', 'C', 'G', 'D', 'A', 'E', 'B', 'F#', 'C#', 'G#', 'D#', 'A#'];

  static String majorName(int fifths) => _majors[fifths + most];
  static String minorName(int fifths) => _minors[fifths + most];

  /// e.g. "No sharps or flats", "1 sharp" or "3 flats".
  static String countName(int fifths) {
    final n = fifths.abs();
    if (n == 0) return 'No sharps or flats';
    return '$n ${fifths > 0 ? 'sharp' : 'flat'}${n == 1 ? '' : 's'}';
  }

  /// e.g. "1 sharp: G major or E minor".
  static String label(int fifths) =>
      '${countName(fifths)}: ${majorName(fifths)} major or ${minorName(fifths)} minor';

  /// The signature a key is written with, using the fewest sharps or flats.
  static int of(MusicKey k) {
    final major = k.major ? k.tonic : (k.tonic + 3) % 12;
    for (var f = -5; f <= 6; f++) {
      if ((f * 7) % 12 == major) return f;
    }
    return 0;
  }

  /// The alteration the signature gives each letter.
  static List<int> alterations(int fifths) {
    final a = List<int>.filled(7, 0);
    for (var i = 0; i < fifths; i++) {
      a[sharpOrder[i]] = 1;
    }
    for (var i = 0; i < -fifths; i++) {
      a[flatOrder[i]] = -1;
    }
    return a;
  }

  /// How to write [midi] under this signature: as the key spells it when the
  /// note belongs to the key; otherwise with a sharp in sharp keys (and in
  /// C) and a flat in flat keys.
  static Spelling spell(int midi, int fifths) {
    final pc = midi % 12;
    final key = alterations(fifths);
    var letter = -1, alter = 0;
    for (var l = 0; l < 7; l++) {
      if ((_natural[l] + key[l]) % 12 == pc) {
        letter = l;
        alter = key[l];
        break;
      }
    }
    if (letter < 0) {
      final white = _natural.indexOf(pc);
      if (white >= 0) {
        letter = white;
      } else if (fifths >= 0) {
        letter = _natural.indexOf(pc - 1);
        alter = 1;
      } else {
        letter = _natural.indexOf((pc + 1) % 12);
        alter = -1;
      }
    }
    return Spelling(letter, alter, (midi - _natural[letter] - alter) ~/ 12 - 1);
  }

  /// The accidental to print before each event of [s] (by index into
  /// [Score.events]): 1 sharp, -1 flat, 0 natural, or null for none.
  ///
  /// A note gets one when it differs from the key signature, or from an
  /// earlier note on the same line or space in its bar. So a sharp is
  /// repeated for every sharp note, which beginners find easier to read, and
  /// a natural always cancels one. The piece a tie carries on gets none.
  static List<int?> accidentals(Score s) {
    final key = alterations(s.fifths);
    final out = List<int?>.filled(s.events.length, null);
    final inBar = <int, int>{};
    var bar = -1;
    for (var i = 0; i < s.events.length; i++) {
      final e = s.events[i];
      if (e.at ~/ 8 != bar) {
        bar = e.at ~/ 8;
        inBar.clear();
      }
      if (!e.isNote) continue;
      final sp = spell(e.midi!, s.fifths);
      final tiedOn = i > 0 && s.events[i - 1].tie;
      final standing = inBar[sp.diatonic] ?? key[sp.letter];
      if (!tiedOn && (sp.alter != key[sp.letter] || sp.alter != standing)) out[i] = sp.alter;
      inBar[sp.diatonic] = sp.alter;
    }
    return out;
  }
}

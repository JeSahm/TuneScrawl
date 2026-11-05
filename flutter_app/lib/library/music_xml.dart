import '../transcription/transcriber.dart';
import 'tune.dart';

/// Writes a tune as MusicXML, the standard file that MuseScore, Finale,
/// Sibelius and Dorico all open (Story 7). Only standard notation goes in:
/// no letter names, bar shading or anything else TuneScrawl adds on screen.
class MusicXml {
  /// Divisions per quarter note. A unit is an eighth, so one division.
  static const int divisions = 2;

  static const _steps = ['C', 'C', 'D', 'D', 'E', 'F', 'F', 'G', 'G', 'A', 'A', 'B'];
  static const _sharp = [false, true, false, true, false, false, true, false, true, false, true, false];

  static String fileName(Tune t) {
    final safe = t.name.replaceAll(RegExp(r'[^A-Za-z0-9 _-]+'), '').trim();
    return '${safe.isEmpty ? 'TuneScrawl idea' : safe}.musicxml';
  }

  static String of(Tune t) {
    final s = t.score;
    final out = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8" standalone="no"?>')
      ..writeln('<score-partwise version="4.0">')
      ..writeln('  <work><work-title>${_escape(t.name)}</work-title></work>')
      ..writeln('  <part-list><score-part id="P1"><part-name>Melody</part-name></score-part></part-list>')
      ..writeln('  <part id="P1">');

    final bars = (s.totalUnits / 8).ceil();
    for (var b = 0; b < bars; b++) {
      out.writeln('    <measure number="${b + 1}">');
      if (b == 0) {
        final (sign, line) = s.clef == Clef.treble ? ('G', 2) : ('F', 4);
        out
          ..writeln('      <attributes><divisions>$divisions</divisions><key><fifths>0</fifths></key>'
              '<time><beats>4</beats><beat-type>4</beat-type></time>'
              '<clef><sign>$sign</sign><line>$line</line></clef></attributes>')
          ..writeln('      <direction placement="above"><direction-type><metronome><beat-unit>quarter</beat-unit>'
              '<per-minute>${s.bpm}</per-minute></metronome></direction-type><sound tempo="${s.bpm}"/></direction>');
      }
      for (var i = 0; i < s.events.length; i++) {
        final e = s.events[i];
        if (e.at ~/ 8 == b) out.writeln(_note(e, tiedFrom: i > 0 && s.events[i - 1].tie && e.isNote));
      }
      if (b == bars - 1) out.writeln('      <barline location="right"><bar-style>light-heavy</bar-style></barline>');
      out.writeln('    </measure>');
    }
    out
      ..writeln('  </part>')
      ..writeln('</score-partwise>');
    return out.toString();
  }

  static String _note(ScoreEvent e, {required bool tiedFrom}) {
    final (type, dot) = switch (e.units) {
      1 => ('eighth', false),
      2 => ('quarter', false),
      3 => ('quarter', true),
      4 => ('half', false),
      6 => ('half', true),
      _ => ('whole', false),
    };
    final b = StringBuffer('      <note>');
    if (e.isNote) {
      final m = e.midi!, pc = m % 12;
      b.write('<pitch><step>${_steps[pc]}</step>${_sharp[pc] ? '<alter>1</alter>' : ''}'
          '<octave>${m ~/ 12 - 1}</octave></pitch>');
    } else {
      b.write(e.units == 8 ? '<rest measure="yes"/>' : '<rest/>');
    }
    b.write('<duration>${e.units}</duration>');
    if (tiedFrom) b.write('<tie type="stop"/>');
    if (e.tie) b.write('<tie type="start"/>');
    b.write('<type>$type</type>${dot ? '<dot/>' : ''}');
    if (e.isNote && _sharp[e.midi! % 12] && !tiedFrom) b.write('<accidental>sharp</accidental>');
    if (tiedFrom || e.tie) {
      b.write('<notations>${tiedFrom ? '<tied type="stop"/>' : ''}${e.tie ? '<tied type="start"/>' : ''}</notations>');
    }
    b.write('</note>');
    return b.toString();
  }

  static String _escape(String s) =>
      s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
}

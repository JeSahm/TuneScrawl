import 'dart:math' as math;

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';

import '../transcription/transcriber.dart';

/// Draws a [Score] on a five-line staff. Every symbol, including the clefs,
/// sharps and rests, is a drawn path, so no music font is needed.
/// Layout ported from drawResult() in app/js/notation.js.
class StaffPainter extends CustomPainter {
  StaffPainter({
    required this.score,
    required this.ink,
    required this.inkSoft,
    required this.rule,
    this.highlight,
    this.accent,
    this.firstBar = 1,
    this.doubtful = const {},
    this.doubtColor,
    this.newest,
    this.playhead = false,
    this.glossy = false,
    this.plain = false,
    this.finalBarline = true,
    this.barInk,
    this.ruleWidth = 1,
  });

  final Score? score;
  final Color ink, inkSoft, rule;

  /// Index into [Score.events] of the note to colour with [accent]: the one
  /// playing, or the one selected for editing. Its tied pieces follow it.
  final int? highlight;
  final Color? accent;

  /// Number printed over the first bar: 1, or later when showing one step.
  final int firstBar;

  /// Bars (counting from 0 in [score]) to shade and label "check" (Story 6).
  final Set<int> doubtful;
  final Color? doubtColor;

  /// The note just heard while recording, drawn lit like [highlight].
  final int? newest;

  /// Draw a glowing bar at [highlight], for playback.
  final bool playhead;

  /// Glass-bead note heads, as in the Aero design.
  final bool glossy;

  /// Standard notation only, for printing: no letter names or "check" marks.
  final bool plain;

  /// End with the heavy double line; false for a line that continues.
  final bool finalBarline;
  final Color? barInk;
  final double ruleWidth;

  static const _aquaBead = [Color(0xFFB8F0FF), Color(0xFF2A9FD8), Color(0xFF0B4F7C)];
  static const _greenBead = [Color(0xFFE0FFB8), Color(0xFF5DBB2F), Color(0xFF2A6F12)];

  late Color _pen = ink;
  bool _lit = false;

  static const double gap = 12; // space between staff lines
  static const double top = 58; // top staff line
  static const double bottom = top + 4 * gap;
  static const double height = 186;
  static const double left = 80; // music starts after the clef, with no key signature
  static const double keyX = 62; // the first sharp or flat of a key signature
  static const double keyStep = 8;
  static const double headOffset = 0.55;
  static const double minPxPerUnit = 32;
  static const double pxPerSecond = 90;
  static const double barPad = 14;
  static const double nameY = bottom + 58;
  static const double numberY = 12;

  static int _ref(Clef c) => c == Clef.treble ? 30 : 18; // E4 or G2 on the bottom line
  static double _y(int d, Clef c) => bottom - (d - _ref(c)) * gap / 2;

  /// Treble-clef staff positions of a key signature's sharps (F5 C5 G5 D5
  /// A4 E5 B4) and flats (B4 E5 A4 D5 G4 C5 F4); the bass clef sits two
  /// octaves (14 positions) lower.
  static const _keySharps = [38, 35, 39, 36, 33, 37, 34];
  static const _keyFlats = [34, 37, 33, 36, 32, 35, 31];

  /// Plain-language note name shown under each note, e.g. "C", "F#" or "Bb",
  /// spelled for the key signature [fifths].
  static String noteName(int midi, [int fifths = 0]) => KeySignature.spell(midi, fifths).name;

  /// Where the music starts: after the clef and any key signature.
  static double leftOf(Score? s) {
    final n = (s?.fifths ?? 0).abs();
    return n == 0 ? left : keyX + n * keyStep + 14;
  }

  static double pxPerUnit(Score s) => math.max(minPxPerUnit, s.unitSeconds * pxPerSecond);
  static double _slotX(Score s, num u) => leftOf(s) + u * pxPerUnit(s) + (u ~/ 8) * barPad;
  static double _barX(Score s, int b) => leftOf(s) + b * 8 * pxPerUnit(s) + (b - 1) * barPad + barPad / 2;

  /// Width needed to draw [s]; the staff fills at least the available width.
  static double widthFor(Score? s) => s == null ? 0 : widthForBars(s, (s.totalUnits / 8).ceil());

  /// Width of [bars] bars of music at [s]'s spacing.
  static double widthForBars(Score s, int bars) => _barX(s, bars) + 28;

  /// Horizontal centre of event [i]'s note head or rest.
  static double eventX(Score s, int i) => _slotX(s, s.events[i].at) + headOffset * pxPerUnit(s);

  /// What a tap at [p] landed on, as a glossary key, so tapping any symbol
  /// can explain it (Story 7). Null when it landed outside the music.
  static String? elementAt(Score? s, Offset p) {
    if (p.dy < 0 || p.dy > height) return null;
    final clefEnd = (s?.fifths ?? 0) == 0 ? left - 8 : keyX - 4;
    if (p.dx < clefEnd) return (s?.clef ?? Clef.treble) == Clef.treble ? 'treble clef' : 'bass clef';
    if (s == null) return 'staff';
    if (p.dx < leftOf(s) - 8) return 'key signature';
    if (p.dy < top - 24) return 'bar number';
    final bars = (s.totalUnits / 8).ceil();
    if ((p.dx - (_barX(s, bars) - 3)).abs() < 6) return 'final barline';
    for (var b = 1; b < bars; b++) {
      if ((p.dx - _barX(s, b)).abs() < 4) return 'barline';
    }

    int? nearest;
    var best = 16.0;
    final marks = KeySignature.accidentals(s);
    for (var i = 0; i < s.events.length; i++) {
      final cx = eventX(s, i);
      final mark = marks[i];
      if (mark != null && p.dx >= cx - 19 && p.dx < cx - 8) {
        return switch (mark) { 1 => 'sharp', -1 => 'flat', _ => 'natural' };
      }
      final d = (p.dx - cx).abs();
      if (d < best) {
        best = d;
        nearest = i;
      }
    }
    if (nearest == null) return 'staff';
    final e = s.events[nearest];
    if (!e.isNote) {
      return switch (e.units) { 8 => 'whole rest', 4 => 'half rest', 2 => 'quarter rest', _ => 'eighth rest' };
    }
    if (p.dy > bottom + 40) return 'note name';
    if (e.tie || (nearest > 0 && s.events[nearest - 1].tie)) return 'tied note';
    return switch (e.units) {
      1 => 'eighth note',
      2 => 'quarter note',
      3 => 'dotted quarter note',
      4 => 'half note',
      6 => 'dotted half note',
      _ => 'whole note',
    };
  }

  Paint get _stroke => Paint()
    ..color = _pen
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Paint get _fill => Paint()..color = _pen;

  /// Text with its top-left at [at]: through a [StaffTextSink] when the
  /// canvas is one (a PDF page),
  /// otherwise laid out and painted as usual.
  void _text(Canvas canvas, String text, Offset at, {required Color color, double size = 11, bool bold = false}) {
    if (canvas is StaffTextSink) {
      (canvas as StaffTextSink).drawText(text, at, size: size, bold: bold);
      return;
    }
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Roboto',
          fontSize: size,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final lines = Paint()
      ..color = rule
      ..strokeWidth = ruleWidth;
    for (var i = 0; i < 5; i++) {
      final y = top + i * gap;
      canvas.drawLine(Offset(12, y), Offset(size.width - 12, y), lines);
    }
    final s = score;
    _drawClef(canvas, s?.clef ?? Clef.treble);
    if (s == null) return;
    _drawKeySignature(canvas, s.fifths, s.clef);

    final bars = (s.totalUnits / 8).ceil();
    for (var b = 0; b < bars; b++) {
      final x0 = b == 0 ? leftOf(s) - 8 : _barX(s, b), x1 = _barX(s, b + 1);
      final doubt = !plain && doubtful.contains(b) && doubtColor != null;
      if (doubt) {
        canvas.drawRect(
          Rect.fromLTRB(x0, numberY - 4, x1, nameY + 4),
          Paint()..color = doubtColor!.withValues(alpha: 0.12),
        );
      }
      // Bar numbers show the tune's structure without reading notation (Story 7).
      _text(canvas, '${firstBar + b}', Offset(x0 + 6, numberY), color: inkSoft);
      if (doubt) {
        final w = '${firstBar + b}'.length * 7.0;
        _text(canvas, 'check', Offset(x0 + 12 + w, numberY), color: doubtColor!, bold: true);
      }
    }

    // While playing, a glowing bar stands at the note being heard.
    if (playhead && highlight != null && highlight! < s.events.length) {
      final x = eventX(s, highlight!) - 16;
      final bar = RRect.fromRectAndRadius(Rect.fromLTWH(x, top - 16, 5, bottom - top + 32), const Radius.circular(3));
      canvas.drawRRect(
        bar,
        Paint()
          ..color = const Color(0xE650D23C)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawRRect(
        bar,
        Paint()
          ..shader = const LinearGradient(colors: [Color(0xFF9CF08A), Color(0xFF3FB52F)]).createShader(bar.outerRect),
      );
    }

    final heads = <int, ({double x, double y, bool up})>{};
    var lit = false;
    final marks = KeySignature.accidentals(s);
    for (var i = 0; i < s.events.length; i++) {
      final e = s.events[i];
      lit = i == highlight || i == newest || (lit && i > 0 && s.events[i - 1].tie);
      _lit = lit && accent != null;
      _pen = _lit ? accent! : ink;
      final cx = eventX(s, i);
      if (e.isNote) {
        heads[i] = _drawNote(canvas, cx, e, s.clef, s.fifths,
            mark: marks[i], continued: i > 0 && s.events[i - 1].tie);
      } else {
        _drawRest(canvas, cx, e.units);
      }
    }
    _pen = ink;
    _lit = false;

    for (var i = 0; i < s.events.length - 1; i++) {
      final a = heads[i], b = heads[i + 1];
      if (!s.events[i].tie || a == null || b == null) continue;
      final dir = a.up ? 1.0 : -1.0;
      final y = a.y + dir * 8;
      canvas.drawPath(
        Path()
          ..moveTo(a.x + 6, y)
          ..quadraticBezierTo((a.x + b.x) / 2, y + dir * 9, b.x - 6, y),
        _stroke..strokeWidth = 1.6,
      );
    }

    _pen = barInk ?? ink;
    final barPaint = _stroke..strokeWidth = glossy ? 1.6 : 1.2;
    for (var b = 1; b < bars; b++) {
      final x = _barX(s, b);
      canvas.drawLine(Offset(x, top), Offset(x, bottom), barPaint);
    }
    final end = _barX(s, bars);
    if (finalBarline) {
      canvas.drawLine(Offset(end - 6, top), Offset(end - 6, bottom), barPaint);
      canvas.drawRect(Rect.fromLTWH(end - 3, top, 4, bottom - top), _fill);
    } else {
      canvas.drawLine(Offset(end - 3, top), Offset(end - 3, bottom), barPaint);
    }
    _pen = ink;
  }

  ({double x, double y, bool up}) _drawNote(Canvas canvas, double cx, ScoreEvent e, Clef clef, int fifths,
      {required int? mark, required bool continued}) {
    final midi = e.midi!;
    final d = KeySignature.spell(midi, fifths).diatonic;
    final ref = _ref(clef);
    final y = _y(d, clef);
    final step = d - ref;
    final thin = _stroke..strokeWidth = 1.3;

    for (var k = -2; k >= step; k -= 2) {
      final ly = _y(ref + k, clef);
      canvas.drawLine(Offset(cx - 10, ly), Offset(cx + 10, ly), thin);
    }
    for (var k = 10; k <= step; k += 2) {
      final ly = _y(ref + k, clef);
      canvas.drawLine(Offset(cx - 10, ly), Offset(cx + 10, ly), thin);
    }

    switch (mark) {
      case 1:
        _drawSharp(canvas, cx - 17, y);
      case -1:
        _drawFlat(canvas, cx - 15, y);
      case 0:
        _drawNatural(canvas, cx - 16, y);
    }

    final open = e.units >= 4;
    canvas.save();
    canvas.translate(cx, y);
    canvas.rotate(-20 * math.pi / 180);
    final head = Rect.fromCenter(center: Offset.zero, width: 12.8, height: 9);
    if (glossy) {
      // Aero: a glass bead, aqua, or green while lit; open heads ringed.
      canvas.drawOval(
        head.shift(const Offset(0, 1)),
        Paint()
          ..color = const Color(0x55003250)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
      );
      if (open) {
        canvas.drawOval(head, Paint()..color = const Color(0xFFFFFFFF));
        canvas.drawOval(
          head.deflate(1),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2
            ..color = _lit ? const Color(0xFF3F9A1F) : const Color(0xFF1D82B8),
        );
      } else {
        canvas.drawOval(
          head,
          Paint()
            ..shader = RadialGradient(
              center: const Alignment(-0.3, -0.4),
              colors: _lit ? _greenBead : _aquaBead,
              stops: const [0, 0.45, 1],
            ).createShader(head),
        );
      }
    } else if (open) {
      canvas.drawOval(head, _stroke..strokeWidth = 1.7);
    } else {
      canvas.drawOval(head, _fill);
    }
    canvas.restore();

    final up = step < 4;
    if (e.units < 8) {
      final sx = up ? cx + 5.7 : cx - 5.7;
      final tip = up ? y - 3.5 * gap : y + 3.5 * gap;
      canvas.drawLine(Offset(sx, y + (up ? -1 : 1)), Offset(sx, tip), thin);
      if (e.units == 1) {
        final dy = up ? 1.0 : -1.0;
        canvas.drawPath(
          Path()
            ..moveTo(sx, tip)
            ..relativeCubicTo(1, 8 * dy, 11, 11 * dy, 7, 24 * dy),
          _stroke..strokeWidth = 1.6,
        );
      }
    }

    if (e.units == 3 || e.units == 6) {
      final onLine = step.isEven;
      canvas.drawCircle(Offset(cx + 11, onLine ? y - gap / 2 : y), 1.9, _fill);
    }

    if (!continued && !plain) {
      final tp = TextPainter(
        text: TextSpan(
          text: noteName(midi, fifths),
          style: TextStyle(fontFamily: 'Roboto', fontSize: 11, fontWeight: FontWeight.w500, color: inkSoft),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, nameY - tp.height + 3));
    }
    return (x: cx, y: y, up: up);
  }

  void _drawSharp(Canvas canvas, double x, double y) {
    final p = _stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.butt;
    canvas.drawLine(Offset(x + 2, y - 9), Offset(x + 2, y + 10), p);
    canvas.drawLine(Offset(x + 6, y - 10), Offset(x + 6, y + 9), p);
    final bar = p..strokeWidth = 2.4;
    canvas.drawLine(Offset(x - 0.5, y - 2), Offset(x + 8.5, y - 5), bar);
    canvas.drawLine(Offset(x - 0.5, y + 4), Offset(x + 8.5, y + 1), bar);
  }

  /// A flat with its stem at [x]: a tall stem and a rounded bowl on the
  /// line or space [y].
  void _drawFlat(Canvas canvas, double x, double y) {
    final p = _stroke..strokeWidth = 1.3;
    canvas.drawLine(Offset(x, y - 15), Offset(x, y + 5), p);
    canvas.drawPath(
      Path()
        ..moveTo(x, y + 5)
        ..cubicTo(x + 11, y - 1, x + 8, y - 7, x, y - 1.5),
      p..strokeWidth = 1.8,
    );
  }

  /// A natural: two offset stems joined by two thick slanted bars.
  void _drawNatural(Canvas canvas, double x, double y) {
    final p = _stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.butt;
    canvas.drawLine(Offset(x + 1, y - 10), Offset(x + 1, y + 4), p);
    canvas.drawLine(Offset(x + 7, y - 4), Offset(x + 7, y + 10), p);
    final bar = p..strokeWidth = 2.4;
    canvas.drawLine(Offset(x + 1, y - 2), Offset(x + 7, y - 4), bar);
    canvas.drawLine(Offset(x + 1, y + 4), Offset(x + 7, y + 2), bar);
  }

  /// The signature's sharps or flats, in their standard order and places.
  void _drawKeySignature(Canvas canvas, int fifths, Clef clef) {
    final shift = clef == Clef.treble ? 0 : 14;
    for (var i = 0; i < fifths.abs(); i++) {
      final x = keyX + i * keyStep;
      if (fifths > 0) {
        _drawSharp(canvas, x - 2, _y(_keySharps[i] - shift, clef));
      } else {
        _drawFlat(canvas, x, _y(_keyFlats[i] - shift, clef));
      }
    }
  }

  void _drawRest(Canvas canvas, double cx, int units) {
    final mid = top + 2 * gap;
    switch (units) {
      case 8: // whole rest hangs from the fourth line
        canvas.drawRect(Rect.fromLTWH(cx - 6, top + gap, 12, 6), _fill);
      case 4: // half rest sits on the middle line
        canvas.drawRect(Rect.fromLTWH(cx - 6, mid - 6, 12, 6), _fill);
      case 2: // quarter rest: a zigzag
        canvas.drawPath(
          Path()
            ..moveTo(cx - 2, mid - 17)
            ..lineTo(cx + 4, mid - 9)
            ..lineTo(cx - 2, mid - 2)
            ..lineTo(cx + 4, mid + 5)
            ..quadraticBezierTo(cx - 5, mid + 3, cx - 1, mid + 12),
          _stroke..strokeWidth = 2.4,
        );
      default: // eighth rest: a dot and a slanted stroke
        canvas.drawCircle(Offset(cx - 3, mid - 5), 2.6, _fill);
        canvas.drawPath(
          Path()
            ..moveTo(cx - 3, mid - 3.5)
            ..quadraticBezierTo(cx + 1, mid - 2.5, cx + 4, mid - 7)
            ..lineTo(cx - 1, mid + 9),
          _stroke..strokeWidth = 1.6,
        );
    }
  }

  void _drawClef(Canvas canvas, Clef clef) {
    final p = _stroke..strokeWidth = 2.2;
    if (clef == Clef.treble) {
      // A G clef: the spiral curls around the G line (second from the bottom).
      final g = top + 3 * gap;
      canvas.drawPath(
        Path()
          ..moveTo(33, g + 3)
          ..cubicTo(26, g + 4, 26, g - 9, 34, g - 9)
          ..cubicTo(44, g - 9, 45, g + 9, 33, g + 10)
          ..cubicTo(19, g + 11, 18, g - 12, 30, g - 22)
          ..cubicTo(37, g - 28, 41, g - 38, 37, g - 46)
          ..cubicTo(33, g - 52, 27, g - 42, 30, g - 30)
          ..lineTo(36, g + 24)
          ..cubicTo(37, g + 32, 27, g + 33, 27, g + 27),
        p,
      );
      canvas.drawCircle(Offset(29, g + 26), 3.2, _fill);
    } else {
      // An F clef: the head sits on the F line (fourth from the bottom),
      // with two dots either side of it.
      final f = top + gap;
      canvas.drawCircle(Offset(25, f + 1), 4, _fill);
      canvas.drawPath(
        Path()
          ..moveTo(23, f)
          ..cubicTo(24, f - 10, 42, f - 12, 43, f + 4)
          ..cubicTo(44, f + 20, 32, f + 32, 20, f + 38),
        p..strokeWidth = 2.6,
      );
      canvas.drawCircle(Offset(51, f - gap / 2), 2.2, _fill);
      canvas.drawCircle(Offset(51, f + gap / 2), 2.2, _fill);
    }
  }

  @override
  bool shouldRepaint(StaffPainter old) =>
      old.score != score ||
      old.highlight != highlight ||
      old.accent != accent ||
      old.ink != ink ||
      old.rule != rule ||
      old.inkSoft != inkSoft ||
      old.firstBar != firstBar ||
      !setEquals(old.doubtful, doubtful) ||
      old.doubtColor != doubtColor ||
      old.newest != newest ||
      old.playhead != playhead ||
      old.glossy != glossy ||
      old.plain != plain;
}

/// A canvas that can also take plain text, such as a PDF page, where
/// laid-out paragraphs can't be read back.
abstract class StaffTextSink {
  void drawText(String text, Offset at, {required double size, bool bold = false});
}

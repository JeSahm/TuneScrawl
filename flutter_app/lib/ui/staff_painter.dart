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

  late Color _pen = ink;

  static const double gap = 12; // space between staff lines
  static const double top = 58; // top staff line
  static const double bottom = top + 4 * gap;
  static const double height = 186;
  static const double left = 80; // music starts after the clef
  static const double headOffset = 0.55;
  static const double minPxPerUnit = 32;
  static const double pxPerSecond = 90;
  static const double barPad = 14;
  static const double nameY = bottom + 58;
  static const double numberY = 12;

  static const _letter = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6];
  static const _sharp = [false, true, false, true, false, false, true, false, true, false, true, false];
  static const _letters = ['C', 'D', 'E', 'F', 'G', 'A', 'B'];

  static int _pc(int m) => ((m % 12) + 12) % 12;
  static int _dia(int m) => (m ~/ 12 - 1) * 7 + _letter[_pc(m)];
  static int _ref(Clef c) => c == Clef.treble ? 30 : 18; // E4 or G2 on the bottom line
  static double _y(int d, Clef c) => bottom - (d - _ref(c)) * gap / 2;

  /// Plain-language note name shown under each note, e.g. "C" or "F#".
  static String noteName(int midi) => _letters[_letter[_pc(midi)]] + (_sharp[_pc(midi)] ? '#' : '');

  static double pxPerUnit(Score s) => math.max(minPxPerUnit, s.unitSeconds * pxPerSecond);
  static double _slotX(Score s, num u) => left + u * pxPerUnit(s) + (u ~/ 8) * barPad;
  static double _barX(Score s, int b) => left + b * 8 * pxPerUnit(s) + (b - 1) * barPad + barPad / 2;

  /// Width needed to draw [s]; the staff fills at least the available width.
  static double widthFor(Score? s) => s == null ? 0 : _barX(s, (s.totalUnits / 8).ceil()) + 28;

  /// Horizontal centre of event [i]'s note head or rest.
  static double eventX(Score s, int i) => _slotX(s, s.events[i].at) + headOffset * pxPerUnit(s);

  /// What a tap at [p] landed on, as a glossary key, so tapping any symbol
  /// can explain it (Story 7). Null when it landed outside the music.
  static String? elementAt(Score? s, Offset p) {
    if (p.dy < 0 || p.dy > height) return null;
    if (p.dx < left - 8) return (s?.clef ?? Clef.treble) == Clef.treble ? 'treble clef' : 'bass clef';
    if (s == null) return 'staff';
    if (p.dy < top - 24) return 'bar number';
    final bars = (s.totalUnits / 8).ceil();
    if ((p.dx - (_barX(s, bars) - 3)).abs() < 6) return 'final barline';
    for (var b = 1; b < bars; b++) {
      if ((p.dx - _barX(s, b)).abs() < 4) return 'barline';
    }

    int? nearest;
    var best = 16.0;
    for (var i = 0; i < s.events.length; i++) {
      final e = s.events[i];
      final cx = eventX(s, i);
      final continued = i > 0 && s.events[i - 1].tie;
      if (e.isNote && _sharp[_pc(e.midi!)] && !continued && p.dx >= cx - 19 && p.dx < cx - 8) return 'sharp';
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

  @override
  void paint(Canvas canvas, Size size) {
    final lines = Paint()
      ..color = rule
      ..strokeWidth = 1;
    for (var i = 0; i < 5; i++) {
      final y = top + i * gap;
      canvas.drawLine(Offset(12, y), Offset(size.width - 12, y), lines);
    }
    final s = score;
    _drawClef(canvas, s?.clef ?? Clef.treble);
    if (s == null) return;

    final bars = (s.totalUnits / 8).ceil();
    for (var b = 0; b < bars; b++) {
      final x0 = b == 0 ? left - 8 : _barX(s, b), x1 = _barX(s, b + 1);
      final doubt = doubtful.contains(b) && doubtColor != null;
      if (doubt) {
        canvas.drawRect(
          Rect.fromLTRB(x0, numberY - 4, x1, nameY + 4),
          Paint()..color = doubtColor!.withValues(alpha: 0.12),
        );
      }
      // Bar numbers show the tune's structure without reading notation (Story 7).
      final tp = TextPainter(
        text: TextSpan(
          style: const TextStyle(fontFamily: 'Roboto', fontSize: 11, fontWeight: FontWeight.w500),
          children: [
            TextSpan(text: '${firstBar + b}', style: TextStyle(color: inkSoft)),
            if (doubt) TextSpan(text: '  check', style: TextStyle(color: doubtColor, fontWeight: FontWeight.w700)),
          ],
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x0 + 6, numberY));
    }

    final ppu = pxPerUnit(s);
    final heads = <int, ({double x, double y, bool up})>{};
    var lit = false;
    for (var i = 0; i < s.events.length; i++) {
      final e = s.events[i];
      lit = i == highlight || (lit && i > 0 && s.events[i - 1].tie);
      _pen = lit && accent != null ? accent! : ink;
      final cx = _slotX(s, e.at) + headOffset * ppu;
      if (e.isNote) {
        heads[i] = _drawNote(canvas, cx, e, s.clef, continued: i > 0 && s.events[i - 1].tie);
      } else {
        _drawRest(canvas, cx, e.units);
      }
    }
    _pen = ink;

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

    final barPaint = _stroke..strokeWidth = 1.2;
    for (var b = 1; b < bars; b++) {
      final x = _barX(s, b);
      canvas.drawLine(Offset(x, top), Offset(x, bottom), barPaint);
    }
    final end = _barX(s, bars);
    canvas.drawLine(Offset(end - 6, top), Offset(end - 6, bottom), barPaint);
    canvas.drawRect(Rect.fromLTWH(end - 3, top, 4, bottom - top), _fill);
  }

  ({double x, double y, bool up}) _drawNote(Canvas canvas, double cx, ScoreEvent e, Clef clef,
      {required bool continued}) {
    final midi = e.midi!;
    final d = _dia(midi);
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

    if (_sharp[_pc(midi)] && !continued) _drawSharp(canvas, cx - 17, y);

    final open = e.units >= 4;
    canvas.save();
    canvas.translate(cx, y);
    canvas.rotate(-20 * math.pi / 180);
    final head = Rect.fromCenter(center: Offset.zero, width: 12.8, height: 9);
    if (open) {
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

    if (!continued) {
      final tp = TextPainter(
        text: TextSpan(
          text: noteName(midi),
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
      old.doubtColor != doubtColor;
}

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../library/music_xml.dart';
import '../library/tune.dart';
import '../library/tune_edits.dart';
import 'staff_painter.dart';

/// Prints a tune as a PDF of standard notation: the same [StaffPainter] that
/// draws the screen, in plain black, a few bars to a line. Written by hand
/// because the app takes no packages beyond Flutter (see
/// test/architecture/no_network_test.dart).
class PdfScore {
  static const double pageWidth = 595.28, pageHeight = 841.89; // A4, in points
  static const double margin = 50;
  static const int barsPerLine = 4;
  static const double lineGap = 14;
  static const double headerHeight = 70;

  static String fileName(Tune t) => MusicXml.fileName(t).replaceFirst(RegExp(r'\.musicxml$'), '.pdf');

  static Uint8List of(Tune t) {
    final s = t.score;
    final bars = TuneEdits.barCount(s);
    final scale = (pageWidth - 2 * margin) / StaffPainter.widthForBars(s, barsPerLine);
    final lineHeight = StaffPainter.height * scale + lineGap;

    final pages = <_PdfPage>[];
    var page = _PdfPage(pageHeight);
    var y = margin;
    page.text(t.name, Offset(margin, y), size: 20, bold: true);
    page.text('Tempo ${s.bpm}', Offset(margin, y + 30), size: 10);
    y += headerHeight;

    for (var first = 0; first < bars; first += barsPerLine) {
      if (y + lineHeight > pageHeight - margin) {
        pages.add(page);
        page = _PdfPage(pageHeight);
        y = margin;
      }
      final count = math.min(barsPerLine, bars - first);
      final line = TuneEdits.bars(s, first, count);
      page.origin(Offset(margin, y), scale);
      StaffPainter(
        score: line,
        ink: Colors.black,
        inkSoft: Colors.black,
        rule: Colors.black,
        plain: true,
        firstBar: first + 1,
        finalBarline: first + count >= bars,
        ruleWidth: 0.8,
      ).paint(page, Size(StaffPainter.widthFor(line), StaffPainter.height));
      y += lineHeight;
    }
    pages.add(page);
    if (pages.length > 1) {
      for (final (i, p) in pages.indexed) {
        p
          ..origin(Offset.zero, 1)
          ..text('${i + 1} of ${pages.length}', Offset(pageWidth / 2 - 12, pageHeight - margin + 16), size: 9);
      }
    }
    return _PdfWriter(t.name, pages).bytes();
  }
}

/// A [Canvas] that writes PDF drawing operators. It understands only the
/// calls [StaffPainter] makes; anything else is ignored. Curves are traced
/// as short straight steps, finer than print can show.
class _PdfPage implements Canvas, StaffTextSink {
  _PdfPage(this._pageHeight);

  final double _pageHeight;
  final StringBuffer ops = StringBuffer('1 J 1 j\n');

  // The current transform: x' = a*x + c*y + e, y' = b*x + d*y + f, in PDF
  // points with y running up the page.
  var _m = [1.0, 0.0, 0.0, -1.0, 0.0, 0.0];
  final _stack = <List<double>>[];

  /// Draw from here on with (0, 0) at [topLeft] on the page, scaled.
  void origin(Offset topLeft, double scale) {
    _m = [scale, 0, 0, -scale, topLeft.dx, _pageHeight - topLeft.dy];
    _stack.clear();
  }

  Offset _map(Offset p) => Offset(_m[0] * p.dx + _m[2] * p.dy + _m[4], _m[1] * p.dx + _m[3] * p.dy + _m[5]);
  double get _scale => math.sqrt((_m[0] * _m[3] - _m[1] * _m[2]).abs());
  static String _n(double v) => v.toStringAsFixed(2);

  void _shape(List<Offset> points, Paint paint, {required bool closed}) {
    if (points.length < 2) return;
    final gray = paint.color.computeLuminance() > 0.5 ? 1 : 0;
    final first = _map(points.first);
    ops.write('${_n(first.dx)} ${_n(first.dy)} m\n');
    for (final p in points.skip(1)) {
      final q = _map(p);
      ops.write('${_n(q.dx)} ${_n(q.dy)} l\n');
    }
    if (paint.style == PaintingStyle.fill) {
      ops.write('$gray g ${closed ? 'h ' : ''}f\n');
    } else {
      ops.write('$gray G ${_n(math.max(0.1, paint.strokeWidth * _scale))} w ${closed ? 'h ' : ''}S\n');
    }
  }

  List<Offset> _ellipse(Rect r) => [
        for (var i = 0; i <= 40; i++)
          r.center + Offset(math.cos(i * math.pi / 20) * r.width / 2, math.sin(i * math.pi / 20) * r.height / 2),
      ];

  @override
  void drawText(String text, Offset at, {required double size, bool bold = false}) {
    final p = _map(at + Offset(0, size * 0.85));
    ops.write('BT /${bold ? 'F2' : 'F1'} ${_n(size * _scale)} Tf ${_n(p.dx)} ${_n(p.dy)} Td (${_PdfWriter.escape(text)}) Tj ET\n');
  }

  void text(String text, Offset at, {required double size, bool bold = false}) {
    origin(Offset.zero, 1);
    drawText(text, at, size: size, bold: bold);
  }

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) =>
      _shape([p1, p2], Paint.from(paint)..style = PaintingStyle.stroke, closed: false);

  @override
  void drawRect(Rect rect, Paint paint) =>
      _shape([rect.topLeft, rect.topRight, rect.bottomRight, rect.bottomLeft], paint, closed: true);

  @override
  void drawRRect(RRect rrect, Paint paint) => drawRect(rrect.outerRect, paint);

  @override
  void drawOval(Rect rect, Paint paint) => _shape(_ellipse(rect), paint, closed: true);

  @override
  void drawCircle(Offset c, double radius, Paint paint) =>
      _shape(_ellipse(Rect.fromCircle(center: c, radius: radius)), paint, closed: true);

  @override
  void drawPath(Path path, Paint paint) {
    for (final metric in path.computeMetrics()) {
      final n = math.max(2, (metric.length / 0.8).ceil());
      _shape(
        [for (var i = 0; i <= n; i++) metric.getTangentForOffset(metric.length * i / n)!.position],
        paint,
        closed: metric.isClosed,
      );
    }
  }

  @override
  void save() => _stack.add(List.of(_m));

  @override
  void restore() {
    if (_stack.isNotEmpty) _m = _stack.removeLast();
  }

  @override
  void translate(double dx, double dy) {
    _m[4] += _m[0] * dx + _m[2] * dy;
    _m[5] += _m[1] * dx + _m[3] * dy;
  }

  @override
  void rotate(double radians) {
    final c = math.cos(radians), s = math.sin(radians);
    final [a, b, cc, d, e, f] = _m;
    _m = [a * c + cc * s, b * c + d * s, -a * s + cc * c, -b * s + d * c, e, f];
  }

  @override
  void scale(double sx, [double? sy]) {
    final y = sy ?? sx;
    _m = [_m[0] * sx, _m[1] * sx, _m[2] * y, _m[3] * y, _m[4], _m[5]];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// Puts pages together as a PDF 1.4 file, with the two standard fonts every
/// PDF reader has built in, so nothing is embedded.
class _PdfWriter {
  _PdfWriter(this.title, this.pages);

  final String title;
  final List<_PdfPage> pages;

  static const _winAnsi = {'’': 0x92, '‘': 0x91, '“': 0x93, '”': 0x94, '–': 0x96, '—': 0x97, '…': 0x85};

  /// A PDF string body: brackets and backslashes escaped, and characters
  /// outside the standard fonts' set replaced with "?".
  static String escape(String s) {
    final out = StringBuffer();
    for (final ch in s.split('')) {
      final code = _winAnsi[ch] ?? (ch.codeUnitAt(0) < 256 ? ch.codeUnitAt(0) : 0x3F);
      if (code == 0x28 || code == 0x29 || code == 0x5C) out.write('\\');
      out.writeCharCode(code);
    }
    return out.toString();
  }

  Uint8List bytes() {
    final objects = <String>[
      '<< /Type /Catalog /Pages 2 0 R >>',
      '<< /Type /Pages /Kids [${[for (var i = 0; i < pages.length; i++) '${6 + 2 * i} 0 R'].join(' ')}] /Count ${pages.length} >>',
      '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>',
      '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>',
      '<< /Title (${escape(title)}) /Producer (TuneScrawl) >>',
      for (final (i, p) in pages.indexed) ...[
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${PdfScore.pageWidth} ${PdfScore.pageHeight}] '
            '/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents ${7 + 2 * i} 0 R >>',
        '<< /Length ${p.ops.length} >>\nstream\n${p.ops}endstream',
      ],
    ];
    final out = StringBuffer('%PDF-1.4\n');
    final offsets = <int>[];
    for (final (i, body) in objects.indexed) {
      offsets.add(out.length);
      out.write('${i + 1} 0 obj\n$body\nendobj\n');
    }
    final xref = out.length;
    out
      ..write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n')
      ..writeAll([for (final o in offsets) '${o.toString().padLeft(10, '0')} 00000 n \n'])
      ..write('trailer\n<< /Size ${objects.length + 1} /Root 1 0 R /Info 5 0 R >>\nstartxref\n$xref\n%%EOF\n');
    // Every character is one byte (see [escape]), so offsets are byte offsets.
    return Uint8List.fromList(out.toString().codeUnits);
  }
}

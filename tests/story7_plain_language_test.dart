import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/library/music_xml.dart';
import 'package:tunescrawl/transcription/transcriber.dart';
import 'package:tunescrawl/ui/glossary.dart';
import 'package:tunescrawl/ui/palette.dart';
import 'package:tunescrawl/ui/staff_painter.dart';

import '../support/app_harness.dart';
import '../support/synth.dart' as synth;

/// Story 7: understandable without formal training.
/// One group per acceptance criterion in docs/backlog.md.
void main() {
  final frames = AppHarness.transcriber.framesFromSamples(synth.voice(synth.twinkle), synth.sampleRate);
  final twinkleSteps = ['C', 'C', 'G', 'G', 'A', 'A', 'G', 'F', 'F', 'E', 'E', 'D', 'D', 'C'];
  setUpAll(loadFonts);

  Future<AppHarness> withTune(WidgetTester tester) async {
    final app = AppHarness(tester, takes: [frames]);
    await app.pump();
    await app.recordAndStop();
    return app;
  }

  StaffPainter staff(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((p) => p.painter)
      .whereType<StaffPainter>()
      .single;

  /// Taps the staff at [local], a point in the staff's own coordinates.
  Future<void> tapStaff(WidgetTester tester, Offset local) async {
    await tester.tapAt(tester.getTopLeft(find.byKey(const Key('staff'))) + local);
    await tester.pumpAndSettle();
  }

  group('music words have a plain-language explanation one tap away', () {
    testWidgets('tapping "beats a minute" explains it', (tester) async {
      await withTune(tester);
      await tester.tap(find.byKey(const Key('term-bpm')));
      await tester.pumpAndSettle();
      expect(find.text(Glossary.entries['beats a minute']!), findsOneWidget);
    });

    testWidgets('tapping "bars" explains it', (tester) async {
      await withTune(tester);
      await tester.tap(find.byKey(const Key('term-bar')));
      await tester.pumpAndSettle();
      expect(find.text(Glossary.entries['bar']!), findsOneWidget);
    });

    testWidgets('every word marked as a term on screen has an explanation', (tester) async {
      await withTune(tester);
      final terms = tester.widgetList<Term>(find.byType(Term));
      expect(terms, isNotEmpty);
      for (final t in terms) {
        expect(Glossary.entries, contains(t.entry));
      }
    });

    testWidgets('tapping a symbol on the staff explains it', (tester) async {
      await withTune(tester);
      final s = staff(tester).score!;
      await tapStaff(tester, const Offset(32, 100));
      expect(find.text('Treble clef'), findsOneWidget);
      expect(find.text(Glossary.entries['treble clef']!), findsOneWidget);

      await tapStaff(tester, Offset(StaffPainter.eventX(s, 0), StaffPainter.bottom - 4));
      expect(find.text('Quarter note'), findsOneWidget);

      final half = s.events.indexWhere((e) => e.isNote && e.units == 4);
      await tapStaff(tester, Offset(StaffPainter.eventX(s, half), StaffPainter.bottom - 10));
      expect(find.text('Half note'), findsOneWidget);

      await tester.tap(find.byKey(const Key('close-explanation')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('explanation')), findsNothing);
    });

    test('anything a tap on the staff can land on has an explanation', () {
      // A score with every kind of symbol: notes of every length, a sharp,
      // a tie across a barline, and every rest.
      final events = <ScoreEvent>[
        const ScoreEvent(kind: EventKind.note, midi: 61, units: 1, at: 0),
        const ScoreEvent(kind: EventKind.rest, units: 1, at: 1),
        const ScoreEvent(kind: EventKind.note, midi: 62, units: 2, at: 2),
        const ScoreEvent(kind: EventKind.note, midi: 64, units: 3, at: 4),
        const ScoreEvent(kind: EventKind.note, midi: 65, units: 1, at: 7, tie: true),
        const ScoreEvent(kind: EventKind.note, midi: 65, units: 2, at: 8),
        const ScoreEvent(kind: EventKind.rest, units: 2, at: 10),
        const ScoreEvent(kind: EventKind.note, midi: 67, units: 4, at: 12),
        const ScoreEvent(kind: EventKind.note, midi: 69, units: 6, at: 16),
        const ScoreEvent(kind: EventKind.rest, units: 2, at: 22),
        const ScoreEvent(kind: EventKind.rest, units: 4, at: 24),
        const ScoreEvent(kind: EventKind.note, midi: 71, units: 4, at: 28),
        const ScoreEvent(kind: EventKind.note, midi: 72, units: 8, at: 32),
        const ScoreEvent(kind: EventKind.rest, units: 8, at: 40),
      ];
      final s = Score(bpm: 100, unitSeconds: 0.3, clef: Clef.bass, events: events, noteCount: 9);
      final seen = <String>{};
      for (var x = 0.0; x < StaffPainter.widthFor(s); x += 2) {
        for (var y = 0.0; y <= StaffPainter.height; y += 6) {
          final key = StaffPainter.elementAt(s, Offset(x, y));
          if (key != null) seen.add(key);
        }
      }
      expect(seen, containsAll(['bass clef', 'sharp', 'tied note', 'eighth rest', 'whole rest', 'final barline']));
      for (final key in seen) {
        expect(Glossary.entries, contains(key), reason: 'no explanation for "$key"');
      }
    });
  });

  group('basic structure can be seen without reading notation', () {
    testWidgets('bars are numbered, and a step shows its real bar numbers', (tester) async {
      final app = await withTune(tester);
      expect(staff(tester).firstBar, 1);
      expect(StaffPainter.elementAt(staff(tester).score, const Offset(200, 14)), 'bar number');
      await app.tap(const Key('steps'));
      await app.tap(const Key('step-1'));
      expect(staff(tester).firstBar, 3);
    });
  });

  group('an export is standard, unmodified notation', () {
    testWidgets('Export sheet music saves a MusicXML file of exactly the notes', (tester) async {
      final app = await withTune(tester);
      await app.tap(const Key('export'));
      final file = app.saver.saved.single;
      expect(file.name, 'Idea from Oct 26 312 PM.musicxml');
      expect(file.mimeType, 'application/vnd.recordare.musicxml+xml');
      final xml = file.content;
      expect(xml, contains('<score-partwise version="4.0">'));
      expect(xml, contains('<clef><sign>G</sign><line>2</line></clef>'));
      expect(RegExp('<step>([A-G])</step>').allMatches(xml).map((m) => m.group(1)), twinkleSteps);
      expect(RegExp('<measure ').allMatches(xml).length, 4);
    });

    testWidgets('nothing TuneScrawl adds on screen goes into the file', (tester) async {
      final app = await withTune(tester);
      await app.tap(const Key('export'));
      final xml = app.saver.saved.single.content;
      for (final extra in ['<lyric', 'check', 'confidence', 'step-', 'Interrupted', 'http']) {
        expect(xml.contains(extra), isFalse, reason: 'found "$extra" in the export');
      }
      expect(xml, MusicXml.of((await app.store.load()).single));
    });

    testWidgets('if the browser blocks the file, the app says so', (tester) async {
      final app = await withTune(tester);
      app.saver.fail = true;
      await app.tap(const Key('export'));
      expect(find.text('Not exported'), findsOneWidget);
    });
  });

  group('negative: something with no explanation says so, not a broken tooltip', () {
    testWidgets('a term without an entry states there is no explanation', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: Palette.light.toTheme(Brightness.light),
        home: const Scaffold(body: Center(child: Term('fermata'))),
      ));
      await tester.tap(find.text('fermata'));
      await tester.pumpAndSettle();
      expect(find.text(Glossary.missing), findsOneWidget);
    });
  });
}

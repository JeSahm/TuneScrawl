import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/library/tune_edits.dart';
import 'package:tunescrawl/transcription/pitch_frame.dart';
import 'package:tunescrawl/transcription/transcriber.dart';
import 'package:tunescrawl/ui/home_screen.dart';
import 'package:tunescrawl/ui/staff_painter.dart';

import '../support/app_harness.dart';
import '../support/scores.dart';
import '../support/synth.dart' as synth;

/// Story 6: trustworthy, self-verifiable accuracy.
/// One group per acceptance criterion in docs/backlog.md.
void main() {
  final transcriber = AppHarness.transcriber;
  List<PitchFrame> framesOf(Map<int, double> cents) =>
      transcriber.framesFromSamples(synth.voice(synth.twinkle, cents: cents), synth.sampleRate);

  final clean = framesOf(const {});
  // Bar 2 (A A G) sung a quarter tone sharp: halfway between two notes.
  final bar2Off = framesOf(const {4: 50, 5: 50, 6: 50});
  // Every note a quarter tone off: nothing can be trusted.
  final allOff = framesOf({for (var i = 0; i < 14; i++) i: 50});

  Score scoreOf(List<PitchFrame> frames) => (transcriber.fromFrames(frames) as Transcribed).score;

  StaffPainter staff(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((p) => p.painter)
      .whereType<StaffPainter>()
      .single;

  setUpAll(loadFonts);

  group('a confidence indicator is shown for the whole and for each bar', () {
    test('a clear take is sure of every bar', () {
      final s = scoreOf(clean);
      expect(Confidence.perBar(s), everyElement(greaterThanOrEqualTo(Confidence.doubtful)));
      expect(Confidence.sureness(s), Sureness.sure);
    });

    testWidgets('the idea says how sure TuneScrawl is', (tester) async {
      final app = AppHarness(tester, takes: [clean]);
      await app.pump();
      await app.recordAndStop();
      expect(find.byKey(const Key('sureness')), findsOneWidget);
      expect(find.text('TuneScrawl is sure of every bar.'), findsOneWidget);
    });
  });

  group('a low-confidence bar is flagged, not shown like the others', () {
    test('only the bar sung between two notes is doubtful', () {
      final s = scoreOf(bar2Off);
      expect(Confidence.doubtfulBars(s), [1]);
      expect(Confidence.sureness(s), Sureness.mostlySure);
    });

    testWidgets('the staff shades that bar and the text names it', (tester) async {
      final app = AppHarness(tester, takes: [bar2Off]);
      await app.pump();
      await app.recordAndStop();
      expect(staff(tester).doubtful, {1});
      expect(find.text('Mostly sure.'), findsOneWidget);
      expect(find.text(' Bar 2 is marked '), findsOneWidget);
      expect(find.byKey(const Key('term-check')), findsOneWidget);
    });

    test('a note fixed by hand is no longer doubted', () {
      final s = scoreOf(bar2Off);
      var t = tuneOf(s);
      for (final i in [4, 5, 6]) {
        t = TuneEdits.setPitch(t, i, t.score.pitches[i]);
      }
      expect(Confidence.doubtfulBars(t.score), isEmpty);
    });
  });

  group('playback sounds exactly what the notation shows', () {
    testWidgets('every note and length played is the one written', (tester) async {
      final app = AppHarness(tester, takes: [bar2Off]);
      await app.pump();
      await app.recordAndStop();
      await app.tap(const Key('play'));
      final s = (await app.store.load()).single.score;
      final plan = app.player.plans.last;
      expect([for (final n in plan.notes) n.midi], s.pitches);
      expect([for (final n in plan.notes) (n.seconds / s.unitSeconds).round()], s.durations);
    });
  });

  group('negative: a take too poor to trust is refused and re-recording is asked for', () {
    test('a take of mostly unclear notes is not written down', () {
      final r = transcriber.fromFrames(allOff);
      expect(r, isA<Unreliable>());
      expect((r as Unreliable).reason, UnreliableReason.mostlyUnclear);
    });

    testWidgets('the app says so plainly and saves nothing', (tester) async {
      final app = AppHarness(tester, takes: [allOff]);
      await app.pump();
      await app.recordAndStop();
      expect(find.text('No notes written for this take'), findsOneWidget);
      expect(find.text(unreliableMessages[UnreliableReason.mostlyUnclear]!), findsOneWidget);
      expect(find.textContaining('Record again'), findsOneWidget);
      expect(await app.store.load(), isEmpty);
    });
  });
}

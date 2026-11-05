import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/ui/staff_painter.dart';
import 'package:tunescrawl/ui/steps_panel.dart';

import '../support/app_harness.dart';
import '../support/synth.dart' as synth;

/// Story 4: break the result into small, low-effort next steps.
/// One group per acceptance criterion in docs/backlog.md.
void main() {
  // "Twinkle" twice: 8 bars, so 4 steps of 2 bars.
  final frames = AppHarness.transcriber
      .framesFromSamples(synth.voice([...synth.twinkle, ...synth.twinkle]), synth.sampleRate);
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

  /// Step [i]'s chip carries the done tick.
  bool isDone(int i) =>
      find.descendant(of: find.byKey(Key('step-$i')), matching: find.byIcon(Icons.check)).evaluate().isNotEmpty;

  group('the tune can be viewed as short segments, not only the whole piece', () {
    testWidgets('Learn it in steps shows one 2-bar step instead of all 8 bars', (tester) async {
      final app = await withTune(tester);
      expect(staff(tester).score!.totalUnits, 64);
      await app.tap(const Key('steps'));
      expect(staff(tester).score!.totalUnits, 16);
      for (var i = 0; i < 4; i++) {
        expect(find.byKey(Key('step-$i')), findsOneWidget);
      }
      await app.tap(const Key('steps'));
      expect(staff(tester).score!.totalUnits, 64, reason: 'Show whole tune brings the full piece back');
    });
  });

  group('selecting a segment presents one clear, actionable next step', () {
    testWidgets('a step says which bars it is and what to do with them', (tester) async {
      final app = await withTune(tester);
      await app.tap(const Key('steps'));
      await app.tap(const Key('step-2'));
      expect(find.text('Step 3 of 4 · bars 5–6'), findsOneWidget);
      expect(find.text(StepsPanel.instruction), findsOneWidget);
      expect(find.byKey(const Key('step-done')), findsOneWidget);
    });

    testWidgets('Play this part plays only that step, from its start', (tester) async {
      final app = await withTune(tester);
      await app.tap(const Key('steps'));
      await app.tap(const Key('step-1'));
      await app.tap(const Key('play-step'));
      final plan = app.player.plans.last;
      expect(plan.notes.first.start, 0);
      expect(plan.notes.map((n) => n.midi), [65, 65, 64, 64, 62, 62, 60], reason: 'bars 3–4: F F E E D D C');
    });
  });

  group('completing a segment marks it done and surfaces the next one', () {
    testWidgets('I’ve got it ticks the step and moves to the next', (tester) async {
      final app = await withTune(tester);
      await app.tap(const Key('steps'));
      await app.tap(const Key('step-done'));
      expect(isDone(0), isTrue);
      expect(find.text('Step 2 of 4 · bars 3–4'), findsOneWidget);
      expect(staff(tester).score!.events.first.midi, 65, reason: 'the staff now shows step 2');
    });

    testWidgets('finishing every step says so and offers to start over', (tester) async {
      final app = await withTune(tester);
      await app.tap(const Key('steps'));
      for (var i = 0; i < 4; i++) {
        await app.tap(const Key('step-done'));
      }
      expect(find.text('You’ve learned every step.'), findsOneWidget);
      await app.tap(const Key('steps-restart'));
      expect(find.text('Step 1 of 4 · bars 1–2'), findsOneWidget);
      expect([for (var i = 0; i < 4; i++) isDone(i)], everyElement(isFalse));
    });
  });

  group('negative: returning days later resumes at the exact segment', () {
    testWidgets('a restart reopens the tune at the step left off on', (tester) async {
      final first = await withTune(tester);
      await first.tap(const Key('steps'));
      await first.tap(const Key('step-done'));
      await first.tap(const Key('step-done'));
      expect(find.text('Step 3 of 4 · bars 5–6'), findsOneWidget);

      final later = AppHarness(tester, store: first.store, drafts: first.drafts);
      await later.pump();
      expect(find.textContaining('2 of 4 steps learned'), findsOneWidget);
      final id = (await later.store.load()).single.id;
      await later.tap(Key('tune-$id'));
      expect(find.text('Step 3 of 4 · bars 5–6'), findsOneWidget);
      expect(find.text('Picked up where you left off.'), findsOneWidget);
      expect(isDone(0), isTrue);
      expect(isDone(1), isTrue);
    });
  });
}

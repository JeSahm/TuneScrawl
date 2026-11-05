import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/library/draft_store.dart';
import 'package:tunescrawl/transcription/pitch_frame.dart';

import '../support/app_harness.dart';
import '../support/synth.dart' as synth;

/// Story 5: never lose an idea to an interruption.
/// One group per acceptance criterion in docs/backlog.md. An interruption is
/// a new app started over the same stores while the old one was still
/// recording: stop is never pressed.
void main() {
  final frames = AppHarness.transcriber.framesFromSamples(synth.voice(synth.twinkle), synth.sampleRate);
  final twinkle = [for (final (m, _) in synth.twinkle) m];
  setUpAll(loadFonts);

  /// Presses record and lets the whole take arrive, without pressing stop.
  Future<AppHarness> recordWithoutStopping(WidgetTester tester,
      {List<List<PitchFrame>>? takes, MemoryDraftStore? drafts}) async {
    final app = AppHarness(tester, takes: takes ?? [frames], drafts: drafts);
    await app.pump();
    await tester.tap(find.byKey(const Key('record-button')));
    await tester.pump();
    await tester.pump();
    return app;
  }

  Future<AppHarness> reopen(WidgetTester tester, AppHarness app, {List<List<PitchFrame>> takes = const []}) async {
    // Coming back to the app brings it to the front, so it draws again.
    if (tester.binding.lifecycleState == AppLifecycleState.hidden) {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }
    final next = AppHarness(tester, takes: takes, store: app.store, drafts: app.drafts);
    await next.pump();
    return next;
  }

  Future<void> hideApp(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    await tester.pump();
  }

  group('an interrupted recording is saved as a draft with no action needed', () {
    testWidgets('the take is saved as it goes, every second', (tester) async {
      final app = await recordWithoutStopping(tester);
      final d = app.drafts.load();
      expect(d, isNotNull);
      expect(d!.seconds, greaterThan(frames.last.t - 1));
      expect(find.textContaining('Saved as you go'), findsOneWidget);
    });

    testWidgets('hiding or closing the app saves everything heard so far', (tester) async {
      final app = await recordWithoutStopping(tester);
      await hideApp(tester);
      expect(app.drafts.load()!.frames.length, frames.length);
    });
  });

  group('on reopening, the draft is clearly visible and resumable', () {
    testWidgets('the take comes back as an idea marked Interrupted', (tester) async {
      final app = await recordWithoutStopping(tester);
      await hideApp(tester);
      await reopen(tester, app);
      expect(find.text('Recovered an interrupted recording'), findsOneWidget);
      expect(find.textContaining('· Interrupted'), findsOneWidget, reason: 'marked in the list of ideas');
      expect(find.byKey(const Key('interrupted-label')), findsOneWidget);
      final saved = (await app.store.load()).single;
      expect(saved.interrupted, isTrue);
      expect(saved.score.pitches, twinkle);
      expect(app.drafts.isEmpty, isTrue, reason: 'the draft is now a saved idea');
    });

    testWidgets('Keep recording carries the idea on and clears the mark', (tester) async {
      final app = await recordWithoutStopping(tester);
      await hideApp(tester);
      final next = await reopen(tester, app, takes: [frames]);
      expect(find.text('Keep recording'), findsOneWidget);
      await next.recordAndStop(start: const Key('add-more'));
      final saved = (await app.store.load()).single;
      expect(saved.score.pitches, [...twinkle, ...twinkle]);
      expect(saved.interrupted, isFalse);
    });

    testWidgets('Keep as it is clears the mark without recording more', (tester) async {
      final app = await recordWithoutStopping(tester);
      final next = await reopen(tester, app);
      await next.tap(const Key('keep-as-is'));
      expect(find.byKey(const Key('interrupted-label')), findsNothing);
      expect((await app.store.load()).single.interrupted, isFalse);
    });

    testWidgets('a take being added to an idea is recovered onto that idea', (tester) async {
      final first = AppHarness(tester, takes: [frames, frames]);
      await first.pump();
      await first.recordAndStop();
      await tester.tap(find.byKey(const Key('add-more')));
      await tester.pump();
      await tester.pump();
      await hideApp(tester);
      await reopen(tester, first);
      final saved = (await first.store.load()).single;
      expect(saved.score.pitches, [...twinkle, ...twinkle]);
      expect(saved.interrupted, isTrue);
    });

    testWidgets('cut off before any notes: says there was nothing to keep', (tester) async {
      final app = await recordWithoutStopping(tester, takes: [[]]);
      await reopen(tester, app);
      expect(find.text('Nothing to recover'), findsOneWidget);
      expect(find.textContaining('Your recording from Oct 26, 3:12 PM was interrupted'), findsOneWidget);
      expect(await app.store.load(), isEmpty);
    });
  });

  group('a session finished normally persists with nothing more to do', () {
    testWidgets('after stop, a restart shows the idea as it was, not as a draft', (tester) async {
      final app = AppHarness(tester, takes: [frames]);
      await app.pump();
      await app.recordAndStop();
      expect(app.drafts.isEmpty, isTrue);
      await reopen(tester, app);
      expect(find.text('Recovered an interrupted recording'), findsNothing);
      final saved = (await app.store.load()).single;
      expect(saved.interrupted, isFalse);
      expect(saved.score.pitches, twinkle);
    });
  });

  group('negative: when auto-save itself fails, the user is told', () {
    testWidgets('while recording, a warning says the draft isn’t saving', (tester) async {
      await recordWithoutStopping(tester, drafts: MemoryDraftStore()..failWrites = true);
      expect(find.text('Draft not saving'), findsOneWidget);
      expect(find.textContaining('Saved as you go'), findsNothing);
    });

    testWidgets('on reopening, it says the idea was lost', (tester) async {
      final app = await recordWithoutStopping(tester, drafts: MemoryDraftStore()..capacity = 200);
      expect(find.text('Draft not saving'), findsOneWidget);
      await reopen(tester, app);
      expect(find.text('Idea not saved'), findsOneWidget);
      expect(find.textContaining('your browser refused to save it, so it was lost'), findsOneWidget);
    });

    testWidgets('if saving stopped part-way, it keeps the start and says what was lost', (tester) async {
      final app = await recordWithoutStopping(tester, drafts: MemoryDraftStore()..capacity = 4000);
      await reopen(tester, app);
      expect(find.text('Recovered an interrupted recording'), findsOneWidget);
      expect(find.textContaining('Saving stopped after 0:0'), findsOneWidget);
      final saved = (await app.store.load()).single;
      expect(saved.score.pitches, isNotEmpty);
      expect(twinkle.take(saved.score.pitches.length), saved.score.pitches, reason: 'the start of the take, as sung');
    });
  });
}

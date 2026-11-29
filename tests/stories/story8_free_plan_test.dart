import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/library/plan.dart';
import 'package:tunescrawl/library/tune.dart';
import 'package:tunescrawl/library/tune_store.dart';

import '../support/app_harness.dart';
import '../support/scores.dart';
import '../support/synth.dart' as synth;

/// Story 8: a free or low-cost alternative to paid transcription. The free
/// plan is a demo: the limit and price live in lib/library/plan.dart.
/// One group per acceptance criterion in docs/backlog.md.
void main() {
  final frames = AppHarness.transcriber.framesFromSamples(synth.voice(synth.twinkle), synth.sampleRate);
  setUpAll(loadFonts);

  /// A store already holding [count] ideas started at [when].
  Future<MemoryTuneStore> withIdeas(int count, {DateTime? when}) async {
    final store = MemoryTuneStore();
    for (var i = 0; i < count; i++) {
      await store.save(Tune(id: 'old-$i', name: 'Old idea $i', createdAt: when ?? fixedNow, score: threeBars()));
    }
    return store;
  }

  group('no payment is needed to see the sheet music for an idea', () {
    testWidgets('a take becomes notation with no paywall or price in sight', (tester) async {
      final app = AppHarness(tester, takes: [frames]);
      await app.pump();
      await app.recordAndStop();
      expect(find.bySemanticsLabel('Sheet music, 14 notes in treble clef'), findsOneWidget);
      expect(find.textContaining(Plan.plusPrice), findsNothing);
      expect(find.textContaining(Plan.plusName), findsNothing);
    });
  });

  group('using it again and again stays free', () {
    testWidgets('every idea up to the monthly limit is free', (tester) async {
      final app = AppHarness(tester, takes: [frames], store: await withIdeas(Plan.freeIdeasPerMonth - 1));
      await app.pump();
      await app.recordAndStop();
      expect((await app.store.load()).length, Plan.freeIdeasPerMonth);
      expect(find.text('Free plan limit reached'), findsNothing);
    });

    testWidgets('ideas from earlier months don’t count against this one', (tester) async {
      final store = await withIdeas(Plan.freeIdeasPerMonth, when: DateTime(2026, 9, 30));
      final app = AppHarness(tester, takes: [frames], store: store);
      await app.pump();
      expect(find.textContaining('Free plan: 0 of ${Plan.freeIdeasPerMonth}'), findsOneWidget);
      await app.recordAndStop();
      expect(app.recorder.starts, 1);
    });
  });

  group('the upsell is kept apart from the core, which stays free', () {
    testWidgets('at the limit, existing ideas still open, play, edit, export and grow', (tester) async {
      final app = AppHarness(tester, takes: [frames], store: await withIdeas(Plan.freeIdeasPerMonth));
      await app.pump();
      await app.tap(const Key('tune-old-0'));
      await app.tap(const Key('play'));
      expect(app.player.plans, hasLength(1));
      await app.tap(const Key('export'));
      expect(app.saver.saved, hasLength(1));
      await app.tap(const Key('edit'));
      await app.tap(const Key('note-0'));
      await app.tap(const Key('raise'));
      await app.recordAndStop(start: const Key('add-more'));
      expect(app.recorder.starts, 1, reason: 'adding to an idea is not a new idea');
      expect(find.text('Free plan limit reached'), findsNothing);
    });

    testWidgets('the plan is shown below the ideas, not mixed in with them', (tester) async {
      final app = AppHarness(tester, store: await withIdeas(3));
      await app.pump();
      final usage = find.byKey(const Key('plan-usage'));
      expect(find.textContaining('Free plan: 3 of ${Plan.freeIdeasPerMonth} new ideas this month'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        expect(tester.getTopLeft(usage).dy, greaterThan(tester.getBottomLeft(find.byKey(Key('tune-old-$i'))).dy));
      }
    });

    testWidgets('a recording interrupted at the limit is still recovered', (tester) async {
      final first = AppHarness(tester, takes: [frames], store: await withIdeas(Plan.freeIdeasPerMonth - 1));
      await first.pump();
      await tester.tap(find.byKey(const Key('record-button')));
      await tester.pump();
      await tester.pump();
      // Closed mid-take; the draft makes the 20th idea on reopening.
      final next = AppHarness(tester, store: first.store, drafts: first.drafts);
      await next.pump();
      expect((await next.store.load()).where((t) => t.interrupted), hasLength(1));
    });
  });

  group('negative: at the limit, the app says so and what it costs to go on', () {
    testWidgets('record at the limit states the limit and the price, and records nothing', (tester) async {
      final app = AppHarness(tester, takes: [frames], store: await withIdeas(Plan.freeIdeasPerMonth));
      await app.pump();
      await app.tap(const Key('record-button'));
      expect(app.recorder.starts, 0, reason: 'not silently recording a take that can’t be kept');
      expect(find.text('Free plan limit reached'), findsOneWidget);
      final message = find.textContaining('${Plan.freeIdeasPerMonth} new ideas this month, the free plan’s limit');
      expect(message, findsOneWidget);
      expect(find.textContaining(Plan.plusPrice), findsOneWidget);
      expect(find.textContaining('free again from November 1'), findsOneWidget);
      expect(find.textContaining('no way to pay yet'), findsOneWidget, reason: 'honest that Plus is a demo');
    });
  });
}

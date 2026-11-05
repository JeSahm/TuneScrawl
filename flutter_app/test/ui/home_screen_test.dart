import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/audio/recorder.dart';
import 'package:tunescrawl/library/tune_store.dart';
import 'package:tunescrawl/transcription/transcriber.dart';
import 'package:tunescrawl/ui/home_screen.dart';

import '../support/app_harness.dart';
import '../support/synth.dart' as synth;

/// Renders the real app in the headless test engine: no browser, no device,
/// no network.
void main() {
  final t = AppHarness.transcriber;
  final sungFrames = t.framesFromSamples(synth.voice(synth.twinkle), synth.sampleRate);
  final chordFrames = t.framesFromSamples(synth.chord([60, 64, 67]), synth.sampleRate);

  setUpAll(loadFonts);

  testWidgets('opens ready to record, with no setup and no instrument choice', (tester) async {
    await AppHarness(tester, takes: [sungFrames]).pump();
    expect(find.text('Got a tune in your head? Hum it.'), findsOneWidget);
    expect(find.text('Record an idea'), findsOneWidget);
    expect(find.text('Every idea you record is saved here automatically.'), findsOneWidget);
    expect(find.byType(DropdownButton), findsNothing);
    expect(find.byType(Radio), findsNothing);
  });

  testWidgets('one tap starts listening straight away', (tester) async {
    final app = AppHarness(tester, takes: [sungFrames]);
    await app.pump();
    await tester.tap(find.byKey(const Key('record-button')));
    await tester.pump();
    expect(app.recorder.starts, 1);
    expect(find.textContaining('Recording'), findsOneWidget);
  });

  testWidgets('a sung take is written out as sheet music', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = AppHarness(tester, takes: [sungFrames]);
    await app.pump();
    await app.recordAndStop();
    expect(app.recorder.stops, 1);
    expect(find.bySemanticsLabel(RegExp(r'^Sheet music, 14 notes in treble clef$')), findsOneWidget);
    expect(find.textContaining('14 notes'), findsOneWidget);
    expect(find.textContaining('about 100'), findsOneWidget);
    expect(find.text('Record another idea'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a chord is refused with a clear message instead of wrong notes', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = AppHarness(tester, takes: [chordFrames]);
    await app.pump();
    await app.recordAndStop();
    expect(find.text('No notes written for this take'), findsOneWidget);
    expect(find.text(unreliableMessages[UnreliableReason.noClearPitch]!), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Sheet music')), findsNothing);
    expect(await app.store.load(), isEmpty, reason: 'a refused take is not saved');
    semantics.dispose();
  });

  testWidgets('the record button works for screen readers too', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = AppHarness(tester, takes: [sungFrames]);
    await app.pump();
    final button = find.bySemanticsLabel('Record an idea');
    expect(tester.getSemantics(button).getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    tester.semantics.tap(find.semantics.byLabel('Record an idea'));
    await tester.pump();
    expect(app.recorder.starts, 1);
    semantics.dispose();
  });

  testWidgets('a blocked microphone explains how to fix it', (tester) async {
    final app = AppHarness(tester, micError: const MicException(MicProblem.permissionDenied));
    await app.pump();
    await tester.tap(find.byKey(const Key('record-button')));
    await tester.pumpAndSettle();
    expect(find.text(micMessages[MicProblem.permissionDenied]!), findsOneWidget);
  });

  testWidgets('if saving fails, the app says the idea is not saved', (tester) async {
    final store = MemoryTuneStore()..failWrites = true;
    final app = AppHarness(tester, takes: [sungFrames], store: store);
    await app.pump();
    await app.recordAndStop();
    expect(find.text('Not saved'), findsOneWidget);
    expect(find.text(notSavedMessage), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Sheet music, 14 notes')), findsOneWidget,
        reason: 'the notes stay on screen even though they could not be saved');
  });

  testWidgets('unreadable saved data is reported, not silently dropped', (tester) async {
    final store = MemoryTuneStore()..raw = '{not json';
    await AppHarness(tester, store: store).pump();
    expect(find.text('Saved ideas couldn’t be read'), findsOneWidget);
    expect(store.raw, '{not json', reason: 'nothing is overwritten');
  });

  testWidgets('golden: the sung melody rendered as notation', (tester) async {
    final app = AppHarness(tester, takes: [sungFrames]);
    await app.pump();
    await app.recordAndStop();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sung_twinkle.png'));
  });
}

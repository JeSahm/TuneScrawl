import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/audio/recorder.dart';
import 'package:tunescrawl/main.dart';
import 'package:tunescrawl/transcription/transcriber.dart';
import 'package:tunescrawl/ui/record_screen.dart';

import '../support/fake_recorder.dart';
import '../support/synth.dart' as synth;

/// Renders the real app in the headless test engine: no browser, no device,
/// no network.
void main() {
  final transcriber = Transcriber();
  final sungFrames = transcriber.framesFromSamples(synth.voice(synth.twinkle), synth.sampleRate);
  final chordFrames = transcriber.framesFromSamples(synth.chord([60, 64, 67]), synth.sampleRate);

  setUpAll(() async {
    // Use the bundled font, so text renders as it does in the app.
    final roboto = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Roboto-Medium.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Roboto-Bold.ttf'));
    await roboto.load();
  });

  Future<FakeRecorder> pumpApp(WidgetTester tester, FakeRecorder recorder) async {
    tester.view.physicalSize = const Size(1000, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(TuneScrawlApp(recorder: recorder, transcriber: transcriber));
    return recorder;
  }

  Future<void> recordAndStop(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('record-button')));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const Key('record-button')));
    await tester.pumpAndSettle();
  }

  testWidgets('opens ready to record, with no setup and no instrument choice', (tester) async {
    await pumpApp(tester, FakeRecorder(sungFrames));
    expect(find.text('Got a tune in your head? Hum it.'), findsOneWidget);
    expect(find.text('Record an idea'), findsOneWidget);
    expect(find.byType(DropdownButton), findsNothing);
    expect(find.byType(Radio), findsNothing);
  });

  testWidgets('one tap starts listening straight away', (tester) async {
    final rec = await pumpApp(tester, FakeRecorder(sungFrames));
    await tester.tap(find.byKey(const Key('record-button')));
    await tester.pump();
    expect(rec.starts, 1);
    expect(find.textContaining('Recording'), findsOneWidget);
  });

  testWidgets('a sung take is written out as sheet music', (tester) async {
    final semantics = tester.ensureSemantics();
    final rec = await pumpApp(tester, FakeRecorder(sungFrames));
    await recordAndStop(tester);
    expect(rec.stops, 1);
    expect(find.bySemanticsLabel(RegExp(r'^Sheet music, 14 notes in treble clef$')), findsOneWidget);
    expect(find.textContaining('14 notes'), findsOneWidget);
    expect(find.text('Record another idea'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a chord is refused with a clear message instead of wrong notes', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, FakeRecorder(chordFrames));
    await recordAndStop(tester);
    expect(find.text('No notes written for this take'), findsOneWidget);
    expect(find.text(unreliableMessages[UnreliableReason.noClearPitch]!), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Sheet music')), findsNothing);
    semantics.dispose();
  });

  testWidgets('the record button works for screen readers too', (tester) async {
    final semantics = tester.ensureSemantics();
    final rec = await pumpApp(tester, FakeRecorder(sungFrames));
    final button = find.bySemanticsLabel('Record an idea');
    expect(tester.getSemantics(button).getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    tester.semantics.tap(find.semantics.byLabel('Record an idea'));
    await tester.pump();
    expect(rec.starts, 1);
    semantics.dispose();
  });

  testWidgets('a blocked microphone explains how to fix it', (tester) async {
    await pumpApp(tester, FakeRecorder(const [], error: const MicException(MicProblem.permissionDenied)));
    await tester.tap(find.byKey(const Key('record-button')));
    await tester.pumpAndSettle();
    expect(find.text(micMessages[MicProblem.permissionDenied]!), findsOneWidget);
  });

  testWidgets('golden: the sung melody rendered as notation', (tester) async {
    await pumpApp(tester, FakeRecorder(sungFrames));
    await recordAndStop(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sung_twinkle.png'));
  });
}

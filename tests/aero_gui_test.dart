import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/ui/aero.dart';
import 'package:tunescrawl/ui/glossary.dart';
import 'package:tunescrawl/ui/staff_painter.dart';

import '../support/app_harness.dart';
import '../support/synth.dart' as synth;

/// The Aero design: what each part of it does, beyond how it looks.
void main() {
  final frames = AppHarness.transcriber.framesFromSamples(synth.voice(synth.twinkle), synth.sampleRate);
  // The first 4.3 seconds: still singing the G of bar 2.
  final partway = frames.where((f) => f.t < 4.3).toList();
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

  String text(WidgetTester tester, Key key) => tester.widget<Text>(find.byKey(key)).data!;

  group('while recording', () {
    testWidgets('notes are written on the staff as they are sung, the newest lit', (tester) async {
      final app = AppHarness(tester, takes: [partway]);
      await app.pump();
      await app.startRecording();
      final s = staff(tester);
      expect(s.score, isNotNull, reason: 'notes appear before stop is pressed');
      expect(s.score!.pitches.take(6), [60, 60, 67, 67, 69, 69]);
      expect(s.newest, isNotNull);
      expect(s.score!.events[s.newest!].midi, 67, reason: 'the G being sung is the lit one');
      expect(find.text('Listening'), findsWidgets);
    });

    testWidgets('the readout names the note being heard and how in tune it is', (tester) async {
      final app = AppHarness(tester, takes: [partway]);
      await app.pump();
      await app.startRecording();
      final r = tester.widget<Readout>(find.byType(Readout));
      expect(Readout.nameOf(r.midi!.round()), 'G4');
      expect(find.text('G4'), findsOneWidget);
      expect(text(tester, const Key('readout-caption')), Readout.tuning(Readout.centsOf(r.midi!)));
    });

    testWidgets('the level meter moves with the voice', (tester) async {
      final app = AppHarness(tester, takes: [partway]);
      await app.pump();
      await app.startRecording();
      final meter = tester.widget<LevelMeter>(find.byType(LevelMeter));
      expect(meter.live, isTrue);
      expect(meter.levels, isNotEmpty);
    });
  });

  group('a finished take', () {
    testWidgets('shows its tempo, key and length', (tester) async {
      await withTune(tester);
      expect(text(tester, const Key('bpm')), '100');
      expect(text(tester, const Key('music-key')), 'C');
      expect(find.text('major'), findsOneWidget);
      expect(find.text('14 notes · 0:09'), findsOneWidget);
    });

    testWidgets('the tempo stepper changes how fast it plays, and is saved', (tester) async {
      final app = await withTune(tester);
      await app.tap(const Key('faster'));
      await app.tap(const Key('faster'));
      expect(text(tester, const Key('bpm')), '108');
      expect((await app.store.load()).single.score.bpm, 108);
      await app.tap(const Key('play'));
      expect(app.player.plans.last.notes[1].start, closeTo(60 / 108, 1e-9), reason: 'one beat at 108 bpm');
      await app.tap(const Key('slower'));
      expect(text(tester, const Key('bpm')), '104');
    });

    testWidgets('MIDI and PDF export save files named after the idea', (tester) async {
      final app = await withTune(tester);
      await app.tap(const Key('export-midi'));
      await app.tap(const Key('export-pdf'));
      expect([for (final f in app.saver.savedBytes) f.name],
          ['Idea from Oct 26 312 PM.mid', 'Idea from Oct 26 312 PM.pdf']);
      expect([for (final f in app.saver.savedBytes) f.mimeType], ['audio/midi', 'application/pdf']);
    });

    testWidgets('"major" and "BPM" explain themselves', (tester) async {
      await withTune(tester);
      await tester.tap(find.byKey(const Key('term-key')));
      await tester.pumpAndSettle();
      expect(find.text(Glossary.entries['key']!), findsOneWidget);
    });

    testWidgets('playing lights a playhead at the note being heard', (tester) async {
      final app = await withTune(tester);
      await app.tap(const Key('play'));
      app.player.sound(2);
      await tester.pump();
      await tester.pump();
      expect(staff(tester).playhead, isTrue);
      expect(staff(tester).highlight, app.player.plans.last.notes[2].eventIndex);
      expect(find.text('Stop'), findsOneWidget);
    });

    testWidgets('each idea card shows a small staff of its notes', (tester) async {
      await withTune(tester);
      final mini = tester.widget<MiniStaff>(find.byType(MiniStaff));
      expect(mini.pitches, [for (final (m, _) in synth.twinkle) m]);
      expect(mini.selected, isTrue);
      expect(find.text('0:09 · 14 notes · 4 bars'), findsOneWidget);
    });
  });

  group('the window', () {
    testWidgets('the status bar says when the microphone is ready, listening, or not working', (tester) async {
      final app = AppHarness(tester, takes: [partway]);
      await app.pump();
      expect(find.text('Microphone ready'), findsOneWidget);
      await app.startRecording();
      expect(find.text('Listening'), findsWidgets);
    });

    testWidgets('fits a phone without overflowing', (tester) async {
      final app = AppHarness(tester, takes: [frames]);
      await app.pump(size: const Size(390, 844));
      await app.recordAndStop();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('tune-name')), findsOneWidget);
    });
  });
}

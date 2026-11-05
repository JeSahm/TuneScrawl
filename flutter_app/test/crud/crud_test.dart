import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/library/tune_edits.dart';
import 'package:tunescrawl/transcription/pitch_frame.dart';
import 'package:tunescrawl/transcription/transcriber.dart';
import 'package:tunescrawl/ui/home_screen.dart';
import 'package:tunescrawl/ui/staff_painter.dart';

import '../support/app_harness.dart';
import '../support/synth.dart' as synth;

/// CRUD checks for a tune, using these definitions:
///   C: the user creates a new file for a new tune.
///   R: the user reads the tune after it's been recorded, or the machine
///      reads and plays the music for the user.
///   U: the user edits an existing tune, adding more music or editing what
///      was already written.
///   D: the user deletes a section of a tune or a whole tune.
///
/// Every test opens with its evidence: the definition it checks, the
/// requirement it traces to, the code under test, and why the assertion
/// proves the claim. "Restart" means pumping a brand-new app over the same
/// store: nothing carries over except what was saved.
void main() {
  final transcriber = AppHarness.transcriber;
  final sungFrames = transcriber.framesFromSamples(synth.voice(synth.twinkle), synth.sampleRate);

  // A different, shorter tune: the first seven notes of Twinkle, two
  // semitones higher (D D A A B B A).
  final otherMelody = [for (final (m, b) in synth.twinkle.take(7)) (m + 2, b)];
  final otherFrames = transcriber.framesFromSamples(synth.voice(otherMelody), synth.sampleRate);
  final chordFrames = transcriber.framesFromSamples(synth.chord([60, 64, 67]), synth.sampleRate);

  Score scoreOf(List<PitchFrame> frames) => (transcriber.fromFrames(frames) as Transcribed).score;
  final twinklePitches = [for (final (m, _) in synth.twinkle) m];

  setUpAll(loadFonts);

  group('C: create', () {
    /// Verb: C. Claim: recording a take creates a new tune.
    /// Evidence:
    ///   Definition: "the user creates a new file for a new tune"
    ///   Requirement: docs/backlog.md:15, Story 1 ("when they open the app and
    ///     hum or play it, then a sheet music transcription appears")
    ///   Code under test: lib/ui/home_screen.dart, _start and _stop, which
    ///     create a Tune from the transcribed Score
    ///   Why this proves it: the staff starts labelled "Empty staff" and ends
    ///     labelled as sheet music with 14 notes, and the tune appears in the
    ///     ideas list, so a tune exists that didn't before.
    testWidgets('recording a take creates a new tune', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness(tester, takes: [sungFrames]);
      await app.pump();
      expect(find.bySemanticsLabel('Empty staff'), findsOneWidget);
      expect(find.text('Got a tune in your head? Hum it.'), findsOneWidget);

      await app.recordAndStop();

      expect(find.bySemanticsLabel('Sheet music, 14 notes in treble clef'), findsOneWidget);
      expect(find.textContaining('14 notes'), findsOneWidget);
      expect(find.textContaining('about 100'), findsOneWidget);
      expect(find.bySemanticsLabel('Empty staff'), findsNothing);
      expect(find.text('Idea from Oct 26, 3:12 PM'), findsWidgets);
      semantics.dispose();
    });

    /// Verb: C. Claim: each recording creates a separate new tune rather than
    ///   adding to the previous one.
    /// Evidence:
    ///   Definition: "a new file for a new tune", one tune per recording
    ///   Requirement: docs/backlog.md:15, Story 1; the button reads "Record
    ///     another idea" after a take
    ///   Code under test: home_screen.dart, _stop creating a new Tune when not
    ///     appending
    ///   Why this proves it: the second take has 7 notes. If it were added to
    ///     the first (14), the label would say 21. Exactly 7 on screen and two
    ///     separate tunes in the store show a second tune was created.
    testWidgets('a second recording starts a new tune', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness(tester, takes: [sungFrames, otherFrames]);
      await app.pump();
      await app.recordAndStop();
      expect(find.text('Record another idea'), findsOneWidget);

      await app.recordAndStop();

      expect(app.recorder.starts, 2);
      expect(find.bySemanticsLabel('Sheet music, 7 notes in treble clef'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('21 notes')), findsNothing);
      final saved = await app.store.load();
      expect(saved, hasLength(2));
      expect(saved.map((t) => t.score.pitches.length).toSet(), {14, 7});
      semantics.dispose();
    });

    /// Verb: C. Claim: the new tune is saved as a file, so it survives
    ///   restarting the app.
    /// Evidence:
    ///   Definition: "creates a new file"
    ///   Requirement: docs/backlog.md:16, Story 1 ("saved automatically within
    ///     the app so the idea isn't lost if the user closes the app")
    ///   Code under test: home_screen.dart _commit, which calls
    ///     lib/library/tune_store.dart save(); JSON format in
    ///     lib/library/tune.dart
    ///   Why this proves it: no save button is pressed. After a restart (a new
    ///     app reading only the store) the tune is listed with its 14 notes,
    ///     so it was written out automatically. The browser version of the
    ///     same store is checked across a real page reload by
    ///     tool/verify_offline.ps1.
    testWidgets('the new tune is saved and survives a restart', (tester) async {
      final first = AppHarness(tester, takes: [sungFrames]);
      await first.pump();
      await first.recordAndStop();

      final restarted = AppHarness(tester, store: first.store);
      await restarted.pump();

      expect(find.text('Idea from Oct 26, 3:12 PM'), findsOneWidget);
      expect(find.text('4 bars'), findsOneWidget);
      expect((await restarted.store.load()).single.score.pitches, twinklePitches);
    });
  });

  group('R: read', () {
    /// Verb: R. Claim: the user can read the tune back after recording.
    /// Evidence:
    ///   Definition: "the user reads the tune after it's been recorded"
    ///   Requirement: docs/backlog.md:15 (a transcription appears) and Story 7
    ///     (understandable without training: letter names under each note)
    ///   Code under test: lib/ui/staff_painter.dart, StaffPainter.noteName and
    ///     paint()
    ///   Why this proves it: the score's notes, named the way the staff names
    ///     them, spell the melody that was sung, and the rendered screen
    ///     matches the approved golden image pixel for pixel.
    testWidgets('the user can read the recorded tune', (tester) async {
      final app = AppHarness(tester, takes: [sungFrames]);
      await app.pump();
      await app.recordAndStop();

      final names = [for (final m in scoreOf(sungFrames).pitches) StaffPainter.noteName(m)];
      expect(names, ['C', 'C', 'G', 'G', 'A', 'A', 'G', 'F', 'F', 'E', 'E', 'D', 'D', 'C']);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('../ui/goldens/sung_twinkle.png'));
    });

    /// Verb: R. Claim: a take the app can't read is never shown as notes.
    /// Evidence:
    ///   Definition: "the user reads the tune", so what's shown must be
    ///     trustworthy
    ///   Requirement: docs/backlog.md:48, Story 3 negative case ("identifies
    ///     that it couldn't confidently process the input ... rather than
    ///     producing a corrupted or misleading transcription")
    ///   Code under test: lib/transcription/reliability.dart and
    ///     home_screen.dart's unreliable notice
    ///   Why this proves it: for a chord the screen shows the refusal and its
    ///     reason, no sheet music exists to misread, and nothing is saved.
    testWidgets('an unreadable take is refused, not shown as notes', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness(tester, takes: [chordFrames]);
      await app.pump();
      await app.recordAndStop();

      expect(find.text('No notes written for this take'), findsOneWidget);
      expect(find.text(unreliableMessages[UnreliableReason.noClearPitch]!), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Sheet music')), findsNothing);
      expect(await app.store.load(), isEmpty);
      semantics.dispose();
    });

    /// Verb: R. Claim: a saved tune can be found and reopened later.
    /// Evidence:
    ///   Definition: "the user reads the tune after it's been recorded"
    ///   Requirement: docs/backlog.md:17, Story 1 ("they can find and reopen
    ///     that transcription")
    ///   Code under test: home_screen.dart _load (reads the store at start)
    ///     and _open (the ideas list)
    ///   Why this proves it: after a restart the staff is empty. Tapping the
    ///     idea in the list brings back the same 14 notes in treble clef, read
    ///     from the store and not from memory.
    testWidgets('a saved tune can be reopened', (tester) async {
      final semantics = tester.ensureSemantics();
      final first = AppHarness(tester, takes: [sungFrames]);
      await first.pump();
      await first.recordAndStop();
      final id = (await first.store.load()).single.id;

      final restarted = AppHarness(tester, store: first.store);
      await restarted.pump();
      expect(find.bySemanticsLabel('Empty staff'), findsOneWidget);

      await restarted.tap(Key('tune-$id'));

      expect(find.bySemanticsLabel('Sheet music, 14 notes in treble clef'), findsOneWidget);
      expect(find.textContaining('14 notes'), findsOneWidget);
      expect(find.textContaining('about 100'), findsOneWidget);
      semantics.dispose();
    });

    /// Verb: R. Claim: the machine plays the tune, and what plays matches the
    ///   notation.
    /// Evidence:
    ///   Definition: "the machine reads and plays the music for the user"
    ///   Requirement: docs/backlog.md:90, Story 6 ("the audio played matches
    ///     exactly what's shown in the notation")
    ///   Code under test: lib/audio/playback_plan.dart (what to sound) and
    ///     home_screen.dart _togglePlayback; the browser sounds it in
    ///     lib/audio/note_player_web.dart
    ///   Why this proves it: pressing "Play notes" hands the player a plan
    ///     whose pitches equal the displayed score's pitches and whose lengths
    ///     equal its written durations at its tempo. The button becomes
    ///     "Stop" while playing and returns when playback ends.
    testWidgets('the machine plays the tune as written', (tester) async {
      final app = AppHarness(tester, takes: [sungFrames]);
      await app.pump();
      await app.recordAndStop();
      final score = (await app.store.load()).single.score;

      await app.tap(const Key('play'));

      final plan = app.player.plans.single;
      expect(plan.notes.map((p) => p.midi), score.pitches);
      expect([for (final p in plan.notes) (p.seconds / score.unitSeconds).round()], score.durations);
      expect(find.text('Stop'), findsOneWidget);

      app.player.sound(0);
      await app.player.finish();
      await tester.pumpAndSettle();
      expect(find.text('Play notes'), findsOneWidget);
    });
  });

  group('U: update', () {
    /// Verb: U. Claim: more music can be added to an existing tune, keeping
    ///   what was already written.
    /// Evidence:
    ///   Definition: "edits an existing tune, adding more music"
    ///   Requirement: from the CRUD definition (no backlog story yet)
    ///   Code under test: lib/library/tune_edits.dart appendTake, via "Add to
    ///     this tune" in home_screen.dart
    ///   Why this proves it: the tune grows from 14 to 21 notes, its first 14
    ///     are unchanged and the new 7 follow, and the store still holds one
    ///     tune, not two.
    testWidgets('more music can be added to a tune', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness(tester, takes: [sungFrames, otherFrames]);
      await app.pump();
      await app.recordAndStop();

      await app.recordAndStop(start: const Key('add-more'));

      expect(find.bySemanticsLabel('Sheet music, 21 notes in treble clef'), findsOneWidget);
      final saved = await app.store.load();
      expect(saved, hasLength(1));
      expect(saved.single.score.pitches, [...twinklePitches, for (final (m, _) in otherMelody) m]);
      semantics.dispose();
    });

    /// Verb: U. Claim: one written note can be changed without affecting the
    ///   others.
    /// Evidence:
    ///   Definition: "editing what was already written"
    ///   Requirement: from the CRUD definition (no backlog story yet)
    ///   Code under test: lib/library/tune_edits.dart setPitch, via the "Edit
    ///     notes" panel in lib/ui/edit_panel.dart
    ///   Why this proves it: raising note 3 (G) turns it into G#; every other
    ///     pitch and every duration in the saved tune is unchanged.
    testWidgets('a written note can be edited', (tester) async {
      final app = AppHarness(tester, takes: [sungFrames]);
      await app.pump();
      await app.recordAndStop();
      final before = (await app.store.load()).single.score;

      await app.tap(const Key('edit'));
      await app.tap(const Key('note-2'));
      expect(find.text('Note 3: G'), findsOneWidget);
      await app.tap(const Key('raise'));

      final after = (await app.store.load()).single.score;
      expect(after.pitches[2], before.pitches[2] + 1);
      expect(find.text('Note 3: G#'), findsOneWidget);
      for (var i = 0; i < before.pitches.length; i++) {
        if (i != 2) expect(after.pitches[i], before.pitches[i], reason: 'note $i');
      }
      expect(after.durations, before.durations);
    });

    /// Verb: U. Claim: a tune can be renamed.
    /// Evidence:
    ///   Definition: "edits an existing tune"
    ///   Requirement: the prototype in app/ lets you rename an idea (its title
    ///     field); this brings that to the Flutter app
    ///   Code under test: lib/library/tune_edits.dart rename, via the name
    ///     field in home_screen.dart
    ///   Why this proves it: after typing a new name and a restart, the list
    ///     shows the new name and not the old one.
    testWidgets('a tune can be renamed', (tester) async {
      final first = AppHarness(tester, takes: [sungFrames]);
      await first.pump();
      await first.recordAndStop();

      await tester.enterText(find.byKey(const Key('tune-name')), 'Chorus hook for Maya');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      final restarted = AppHarness(tester, store: first.store);
      await restarted.pump();
      expect(find.text('Chorus hook for Maya'), findsOneWidget);
      expect(find.text('Idea from Oct 26, 3:12 PM'), findsNothing);
    });
  });

  group('D: delete', () {
    /// Verb: D. Claim: one section can be deleted, leaving the rest unchanged.
    /// Evidence:
    ///   Definition: "deletes a section of a tune"
    ///   Requirement: docs/backlog.md:58, Story 4 (the tune broken into short
    ///     segments); here a section is one 4/4 bar
    ///   Code under test: lib/library/tune_edits.dart deleteBar, via "Delete
    ///     bar 2" in lib/ui/edit_panel.dart
    ///   Why this proves it: bar 2 held notes 5 to 7 (A A G). After deleting
    ///     it, the saved tune is exactly the old notes without those three,
    ///     in the same order, and it is one bar shorter.
    testWidgets('a section of a tune can be deleted', (tester) async {
      final app = AppHarness(tester, takes: [sungFrames]);
      await app.pump();
      await app.recordAndStop();
      final before = (await app.store.load()).single.score;
      expect(TuneEdits.barCount(before), 4);

      await app.tap(const Key('edit'));
      await app.tap(const Key('delete-bar-1'));

      final after = (await app.store.load()).single.score;
      expect(TuneEdits.barCount(after), 3);
      expect(after.pitches, [...before.pitches.sublist(0, 4), ...before.pitches.sublist(7)]);
      expect(find.text('3 bars'), findsOneWidget);
    });

    /// Verb: D. Claim: a whole tune can be deleted, and stays deleted.
    /// Evidence:
    ///   Definition: "deletes ... a whole tune"
    ///   Requirement: docs/backlog.md:157, Story 11 (the ideas library)
    ///   Code under test: home_screen.dart _deleteTune (asks first), then
    ///     lib/library/tune_store.dart delete()
    ///   Why this proves it: after confirming, the tune leaves the list and
    ///     the screen. After a restart the list is still empty and the store
    ///     holds nothing.
    testWidgets('a whole tune can be deleted', (tester) async {
      final first = AppHarness(tester, takes: [sungFrames]);
      await first.pump();
      await first.recordAndStop();

      await first.tap(const Key('delete-tune'));
      expect(find.text('Delete “Idea from Oct 26, 3:12 PM”?'), findsOneWidget);
      await first.tap(const Key('confirm-delete'));

      expect(find.text('Idea from Oct 26, 3:12 PM'), findsNothing);
      expect(find.text('Got a tune in your head? Hum it.'), findsOneWidget);

      final restarted = AppHarness(tester, store: first.store);
      await restarted.pump();
      expect(find.text('Every idea you record is saved here automatically.'), findsOneWidget);
      expect(await restarted.store.load(), isEmpty);
    });
  });
}

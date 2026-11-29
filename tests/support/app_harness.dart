import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/audio/recorder.dart';
import 'package:tunescrawl/library/draft_store.dart';
import 'package:tunescrawl/library/file_saver.dart';
import 'package:tunescrawl/library/tune_store.dart';
import 'package:tunescrawl/main.dart';
import 'package:tunescrawl/transcription/pitch_frame.dart';
import 'package:tunescrawl/transcription/transcriber.dart';

import 'fake_player.dart';

/// A fixed clock, so names like "Idea from Oct 26, 3:12 PM" and the golden
/// image don't change from run to run.
final DateTime fixedNow = DateTime(2026, 10, 26, 15, 12);

/// Loads the bundled font, so text renders as it does in the app.
Future<void> loadFonts() async {
  final roboto = FontLoader('Roboto')
    ..addFont(rootBundle.load('packages/tunescrawl/assets/fonts/Roboto-Light.ttf'))
    ..addFont(rootBundle.load('packages/tunescrawl/assets/fonts/Roboto-Regular.ttf'))
    ..addFont(rootBundle.load('packages/tunescrawl/assets/fonts/Roboto-Medium.ttf'))
    ..addFont(rootBundle.load('packages/tunescrawl/assets/fonts/Roboto-Bold.ttf'));
  await roboto.load();
  // Icons too, so goldens show them rather than placeholder boxes.
  await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
}

/// Plays a different pre-computed take each time recording starts, as if it
/// came from the microphone.
class TakesRecorder implements Recorder {
  TakesRecorder(this.takes, {this.error});

  final List<List<PitchFrame>> takes;
  final MicException? error;
  int starts = 0;
  int stops = 0;

  @override
  Stream<PitchFrame> start() {
    final i = starts++;
    if (error != null) return Stream.error(error!);
    return Stream.fromIterable(takes[i % takes.length]);
  }

  @override
  Future<void> stop() async => stops++;
}

/// Everything one run of the app talks to. Pumping a new [AppHarness] over
/// the same [store] is a restart: a fresh app reading what was saved.
class AppHarness {
  AppHarness(this.tester,
      {List<List<PitchFrame>> takes = const [], MemoryTuneStore? store, MemoryDraftStore? drafts, MicException? micError})
      : recorder = TakesRecorder(takes, error: micError),
        store = store ?? MemoryTuneStore(),
        drafts = drafts ?? MemoryDraftStore(),
        player = FakePlayer(),
        saver = FakeSaver();

  final WidgetTester tester;
  final TakesRecorder recorder;
  final MemoryTuneStore store;
  final MemoryDraftStore drafts;
  final FakePlayer player;
  final FakeSaver saver;

  static final transcriber = Transcriber();

  Future<void> pump({Size size = const Size(1100, 760)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    // Reduced motion, as a person can ask for: the drifting bubbles and the
    // pulsing record ring then stand still, so pumpAndSettle can settle.
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(TuneScrawlApp(
      key: UniqueKey(),
      recorder: recorder,
      transcriber: transcriber,
      store: store,
      drafts: drafts,
      player: player,
      saver: saver,
      now: () => fixedNow,
    ));
    await tester.pumpAndSettle();
  }

  /// Presses record, lets the take arrive, and presses stop.
  Future<void> recordAndStop({Key start = const Key('record-button')}) async {
    await startRecording(start: start);
    await tester.ensureVisible(find.byKey(const Key('record-button')));
    await tester.tap(find.byKey(const Key('record-button')));
    await tester.pumpAndSettle();
    // Back to the top of the window, where the new notes are.
    await tester.ensureVisible(find.text('TuneScrawl'));
    await tester.pumpAndSettle();
  }

  /// Presses record (scrolling to it first) and lets the take arrive,
  /// without pressing stop.
  Future<void> startRecording({Key start = const Key('record-button')}) async {
    await tester.ensureVisible(find.byKey(start));
    await tester.pump();
    await tester.tap(find.byKey(start));
    await tester.pump();
    await tester.pump();
  }

  Future<void> tap(Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }
}

/// Keeps files instead of downloading them. Set [fail] to act like a
/// browser that blocks downloads.
class FakeSaver implements FileSaver {
  final List<({String name, String content, String mimeType})> saved = [];
  bool fail = false;

  @override
  void save(String name, String content, {required String mimeType}) {
    if (fail) throw StateError('downloads blocked');
    saved.add((name: name, content: content, mimeType: mimeType));
  }

  final List<({String name, Uint8List bytes, String mimeType})> savedBytes = [];

  @override
  void saveBytes(String name, Uint8List bytes, {required String mimeType}) {
    if (fail) throw StateError('downloads blocked');
    savedBytes.add((name: name, bytes: bytes, mimeType: mimeType));
  }
}

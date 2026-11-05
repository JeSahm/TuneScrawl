import 'package:flutter/material.dart';

import 'audio/note_player.dart';
import 'audio/recorder.dart';
import 'library/draft_store.dart';
import 'library/file_saver.dart';
import 'library/tune_store.dart';
import 'transcription/transcriber.dart';
import 'ui/home_screen.dart';
import 'ui/palette.dart';

void main() {
  final transcriber = Transcriber();
  runApp(TuneScrawlApp(
    recorder: Recorder.microphone(transcriber),
    transcriber: transcriber,
    store: TuneStore.device(),
    drafts: DraftStore.device(),
    saver: FileSaver.device(),
    player: NotePlayer.device(),
  ));
}

class TuneScrawlApp extends StatelessWidget {
  const TuneScrawlApp({
    super.key,
    required this.recorder,
    required this.transcriber,
    required this.store,
    required this.drafts,
    required this.saver,
    required this.player,
    this.now = DateTime.now,
  });

  final Recorder recorder;
  final Transcriber transcriber;
  final TuneStore store;
  final DraftStore drafts;
  final FileSaver saver;
  final NotePlayer player;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TuneScrawl',
      debugShowCheckedModeBanner: false,
      theme: Palette.light.toTheme(Brightness.light),
      darkTheme: Palette.dark.toTheme(Brightness.dark),
      home: HomeScreen(recorder: recorder, transcriber: transcriber, store: store, drafts: drafts, player: player, saver: saver, now: now),
    );
  }
}

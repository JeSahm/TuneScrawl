import 'package:flutter/material.dart';

import 'audio/recorder.dart';
import 'transcription/transcriber.dart';
import 'ui/palette.dart';
import 'ui/record_screen.dart';

void main() {
  final transcriber = Transcriber();
  runApp(TuneScrawlApp(recorder: Recorder.microphone(transcriber), transcriber: transcriber));
}

class TuneScrawlApp extends StatelessWidget {
  const TuneScrawlApp({super.key, required this.recorder, required this.transcriber});

  final Recorder recorder;
  final Transcriber transcriber;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TuneScrawl',
      debugShowCheckedModeBanner: false,
      theme: Palette.light.toTheme(Brightness.light),
      darkTheme: Palette.dark.toTheme(Brightness.dark),
      home: RecordScreen(recorder: recorder, transcriber: transcriber),
    );
  }
}

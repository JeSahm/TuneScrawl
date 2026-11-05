import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/audio/playback_plan.dart';
import 'package:tunescrawl/transcription/transcriber.dart';

import '../support/app_harness.dart';
import '../support/scores.dart';
import '../support/synth.dart' as synth;

void main() {
  test('plays exactly the written pitches, in order', () {
    final s = threeBars();
    expect(PlaybackPlan.of(s).notes.map((p) => p.midi), s.pitches);
  });

  test('each note lasts its written length at the written tempo', () {
    final s = threeBars();
    final plan = PlaybackPlan.of(s);
    for (var i = 0; i < plan.notes.length; i++) {
      expect(plan.notes[i].seconds, closeTo(s.durations[i] * s.unitSeconds, 1e-9), reason: 'note $i');
    }
  });

  test('a tied note sounds once, for both pieces', () {
    final plan = PlaybackPlan.of(threeBars());
    final b = plan.notes.where((p) => p.midi == 71).toList();
    expect(b, hasLength(1));
    expect(b.single.seconds, closeTo(4 * 0.3, 1e-9));
  });

  test('a rest is silence: the next note starts after it', () {
    final plan = PlaybackPlan.of(threeBars());
    expect(plan.notes.last.start, closeTo(20 * 0.3, 1e-9));
  });

  test('a transcribed take plays back as transcribed', () {
    final t = AppHarness.transcriber;
    final score = (t.fromSamples(synth.voice(synth.twinkle), synth.sampleRate) as Transcribed).score;
    final plan = PlaybackPlan.of(score);
    expect(plan.notes.map((p) => p.midi), score.pitches);
    expect(plan.totalSeconds, closeTo(score.totalUnits * score.unitSeconds, 1e-9));
  });
}

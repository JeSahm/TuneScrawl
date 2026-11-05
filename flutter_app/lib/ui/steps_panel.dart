import 'package:flutter/material.dart';

import '../library/practice.dart';
import '../library/tune.dart';
import 'palette.dart';

/// Story 4: the tune as short steps, one shown at a time with one thing to
/// do, so learning it never means facing the whole sheet at once.
class StepsPanel extends StatelessWidget {
  const StepsPanel({
    super.key,
    required this.tune,
    required this.playing,
    required this.resumed,
    required this.onPlay,
    required this.onDone,
    required this.onGoTo,
    required this.onRestart,
  });

  final Tune tune;
  final bool playing;

  /// Opened at a step left unfinished on an earlier visit.
  final bool resumed;
  final VoidCallback onPlay, onDone, onRestart;
  final ValueChanged<int> onGoTo;

  static const String instruction =
      'Play this part and listen once. Then hum or play along with it until it feels easy.';

  /// e.g. "bars 3–4", or "bar 5" for a last step of one bar.
  static String barsLabel(Tune t, int step) {
    final (first, last) = Practice.barsOf(t.score, step);
    return first == last ? 'bar $first' : 'bars $first–$last';
  }

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final n = Practice.stepCount(tune.score);
    final step = Practice.current(tune);
    final done = Practice.allDone(tune);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(color: c.sheet, border: Border.all(color: c.hair), borderRadius: BorderRadius.circular(4)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < n; i++)
                ChoiceChip(
                  key: Key('step-$i'),
                  // The tick means done, so the chip's own selection tick is off.
                  showCheckmark: false,
                  avatar: tune.stepsDone.contains(i) ? Icon(Icons.check, color: c.action) : null,
                  label: Text('Step ${i + 1}'),
                  tooltip: '${barsLabel(tune, i)}${tune.stepsDone.contains(i) ? ', done' : ''}',
                  selected: !done && i == step,
                  onSelected: (_) => onGoTo(i),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (done) ...[
            Text('You’ve learned every step.', style: text.titleMedium?.copyWith(color: c.ink, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('Press Show whole tune and play it from start to finish.',
                style: text.bodyMedium?.copyWith(color: c.ink)),
            const SizedBox(height: 12),
            TextButton(key: const Key('steps-restart'), onPressed: onRestart, child: const Text('Start over')),
          ] else ...[
            Text('Step ${step + 1} of $n · ${barsLabel(tune, step)}',
                style: text.titleMedium?.copyWith(color: c.ink, fontWeight: FontWeight.w600)),
            if (resumed)
              Text('Picked up where you left off.', style: text.bodySmall?.copyWith(color: c.inkSoft)),
            const SizedBox(height: 4),
            Text(instruction, style: text.bodyMedium?.copyWith(color: c.ink)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: const Key('play-step'),
                  onPressed: onPlay,
                  child: Text(playing ? 'Stop' : 'Play this part'),
                ),
                FilledButton(key: const Key('step-done'), onPressed: onDone, child: const Text('I’ve got it')),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

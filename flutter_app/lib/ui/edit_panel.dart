import 'package:flutter/material.dart';

import '../library/tune_edits.dart';
import '../transcription/transcriber.dart';
import 'palette.dart';
import 'staff_painter.dart';

/// The notes as letter names, one row per bar. Tap a note, then raise or
/// lower it; or delete a whole bar. Letter names instead of noteheads, so it
/// works for people who can't read notation and for screen readers.
class EditPanel extends StatelessWidget {
  const EditPanel({
    super.key,
    required this.score,
    required this.selected,
    required this.onSelect,
    required this.onShift,
    required this.onDeleteBar,
  });

  final Score score;

  /// Selected heard-note index, as in [Score.pitches].
  final int? selected;
  final ValueChanged<int?> onSelect;
  final ValueChanged<int> onShift;
  final ValueChanged<int> onDeleteBar;

  /// (note index, event index, bar) for each heard note.
  static List<({int note, int event, int bar})> notesOf(Score s) {
    final out = <({int note, int event, int bar})>[];
    for (var i = 0; i < s.events.length; i++) {
      final e = s.events[i];
      if (e.isNote && (i == 0 || !s.events[i - 1].tie)) {
        out.add((note: out.length, event: i, bar: e.at ~/ TuneEdits.bar));
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final notes = notesOf(score);
    final bars = TuneEdits.barCount(score);
    final pitches = score.pitches;
    final sel = selected;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(color: c.sheet, border: Border.all(color: c.hair), borderRadius: BorderRadius.circular(4)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Tap a note to change it, or delete a bar you don’t want.',
              style: text.bodyMedium?.copyWith(color: c.inkSoft)),
          const SizedBox(height: 8),
          for (var b = 0; b < bars; b++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(width: 52, child: Text('Bar ${b + 1}', style: text.labelLarge?.copyWith(color: c.ink))),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final n in notes.where((n) => n.bar == b))
                          ChoiceChip(
                            key: Key('note-${n.note}'),
                            label: Text(StaffPainter.noteName(pitches[n.note])),
                            tooltip: 'Note ${n.note + 1}',
                            selected: sel == n.note,
                            onSelected: (on) => onSelect(on ? n.note : null),
                          ),
                        if (!notes.any((n) => n.bar == b))
                          Text('Rest', style: text.bodyMedium?.copyWith(color: c.inkSoft)),
                      ],
                    ),
                  ),
                  TextButton(
                    key: Key('delete-bar-$b'),
                    onPressed: bars > 1 ? () => onDeleteBar(b) : null,
                    child: Text('Delete bar ${b + 1}'),
                  ),
                ],
              ),
            ),
          if (sel != null && sel < pitches.length) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Text('Note ${sel + 1}: ${StaffPainter.noteName(pitches[sel])}',
                    style: text.titleSmall?.copyWith(color: c.ink)),
                const SizedBox(width: 16),
                OutlinedButton(key: const Key('raise'), onPressed: () => onShift(1), child: const Text('Raise')),
                const SizedBox(width: 8),
                OutlinedButton(key: const Key('lower'), onPressed: () => onShift(-1), child: const Text('Lower')),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

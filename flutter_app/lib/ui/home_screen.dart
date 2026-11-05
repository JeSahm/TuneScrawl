import 'dart:async';

import 'package:flutter/material.dart';

import '../audio/note_player.dart';
import '../audio/playback_plan.dart';
import '../audio/recorder.dart';
import '../library/draft_store.dart';
import '../library/file_saver.dart';
import '../library/music_xml.dart';
import '../library/plan.dart';
import '../library/practice.dart';
import '../library/tune.dart';
import '../library/tune_edits.dart';
import '../library/tune_store.dart';
import '../transcription/pitch_frame.dart';
import '../transcription/transcriber.dart';
import 'edit_panel.dart';
import 'glossary.dart';
import 'palette.dart';
import 'staff_painter.dart';
import 'steps_panel.dart';

/// Messages shown instead of notation when a take can't be trusted.
/// Story 3's negative case: say so plainly and ask for one clear source.
const Map<UnreliableReason, String> unreliableMessages = {
  UnreliableReason.tooQuiet:
      'Nothing was loud enough to hear. Move closer to the microphone, then record again.',
  UnreliableReason.noClearPitch:
      'This take didn’t have one clear melody, so no notes were written. Try again with a '
          'single voice or instrument, one note at a time.',
  UnreliableReason.unstablePitch:
      'The pitch kept jumping in this take, so the notes would be guesses. Try again with a '
          'single voice or instrument in a quieter spot.',
  UnreliableReason.noNotes:
      'No notes were long enough to write down. Record again and hold each note a little longer.',
  UnreliableReason.mostlyUnclear:
      'Most of the notes in this take were unclear, so writing them down would mean guessing. '
          'Record again somewhere quiet, holding each note steady.',
};

const Map<MicProblem, String> micMessages = {
  MicProblem.permissionDenied:
      'TuneScrawl needs your microphone to hear your idea. Allow microphone access in your '
          'browser, then press record again.',
  MicProblem.noMicrophone: 'No microphone was found. Connect one, then press record again.',
  MicProblem.unavailable:
      'The microphone couldn’t start. Close other apps that might be using it, then press record again.',
};

const String notSavedMessage =
    'This idea isn’t saved. Your browser refused to store it, so it will be lost when you '
    'close TuneScrawl. Free up space or leave private browsing, then edit the idea to try again.';
const String unreadableLibraryMessage =
    'Your saved ideas couldn’t be read, so the list is empty. Nothing has been deleted.';

// Story 5: never lose an idea to an interruption.
const String draftFailingMessage =
    'Your browser is refusing to save this recording as you go. Keep TuneScrawl open until you '
    'press stop, or the idea will be lost.';

String recoveredMessage(String name, Draft d) =>
    '“$name” was still recording when TuneScrawl closed, so it was kept as a draft. It’s marked '
    'Interrupted in your ideas. Press Keep recording to carry on, or Keep as it is if it’s finished.'
    '${d.saveFailed ? ' Saving stopped after ${_clock(d.seconds)}, so anything after that was lost.' : ''}';

String lostDraftMessage(Draft d) =>
    'Your recording from ${Tune.timeLabel(d.startedAt)} was interrupted, and your browser refused to '
    'save it, so it was lost. Free up space or leave private browsing before you record again.';

String emptyDraftMessage(Draft d) =>
    'Your recording from ${Tune.timeLabel(d.startedAt)} was interrupted before any notes could be '
    'written, so there was nothing to keep.';

String _clock(double s) => '${s ~/ 60}:${(s % 60).floor().toString().padLeft(2, '0')}';

// Story 8: the free plan's limit, kept apart from everything that stays free.
String limitMessage(DateTime now) =>
    'You’ve started ${Plan.freeIdeasPerMonth} new ideas this month, the free plan’s limit. Your ideas '
    'stay free to open, play, edit, export and add to. New ideas are free again from '
    '${Plan.resetsOn(now)}, or ${Plan.plusName} (${Plan.plusPrice}) would lift the limit. '
    '${Plan.plusName} is a demo in this prototype, so there’s no way to pay yet.';

const String exportFailedMessage =
    'The sheet music couldn’t be saved as a file. Check that your browser allows downloads, then '
    'press Export sheet music again.';

enum _Notice {
  none,
  unreliable,
  micError,
  notSaved,
  unreadableLibrary,
  draftFailing,
  recovered,
  lostDraft,
  emptyDraft,
  limit,
  exportFailed,
}

/// The app's one screen: your ideas, the current idea, and the record button.
/// Ideas are saved on this device the moment they're written down, and a
/// recording is saved as a draft while it's still going.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.recorder,
    required this.transcriber,
    required this.store,
    required this.drafts,
    required this.player,
    required this.saver,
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
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Tune> _tunes = [];
  Tune? _current;

  bool _recording = false;
  bool _appending = false;
  final List<PitchFrame> _frames = [];
  StreamSubscription<PitchFrame>? _sub;
  double _elapsed = 0;

  _Notice _notice = _Notice.none;
  String _message = '';

  DateTime? _draftStarted;
  bool _draftFailing = false;

  StreamSubscription<int>? _playing;
  int? _playingEvent;
  bool _editing = false;
  int? _selected;

  /// Showing the tune as steps (Story 4), and whether it opened at a step
  /// left unfinished last time.
  bool _stepping = false;
  bool _resumed = false;

  /// Glossary entry for the staff symbol last tapped (Story 7).
  String? _explained;

  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _nameFocus.addListener(() {
      if (!_nameFocus.hasFocus) _rename(_name.text);
    });
    // The tab being hidden or closed is the interruption most likely to
    // lose a take, so save everything heard so far right then.
    _lifecycle = AppLifecycleListener(onStateChange: (s) {
      if (s != AppLifecycleState.resumed) _saveDraft();
    });
    _load();
  }

  Future<void> _load() async {
    try {
      final tunes = await widget.store.load();
      if (mounted) setState(() => _tunes = tunes);
    } on StoreException {
      if (mounted) setState(() => _show(_Notice.unreadableLibrary, unreadableLibraryMessage));
    }
    if (mounted) await _recover();
  }

  /// A draft left by a recording that never reached stop becomes an idea
  /// marked Interrupted, or a clear note of what couldn't be kept.
  Future<void> _recover() async {
    final d = widget.drafts.load();
    if (d == null) return;
    final result = d.frames.isEmpty ? null : widget.transcriber.fromFrames(d.frames);
    if (result is! Transcribed) {
      widget.drafts.clear();
      setState(() => d.saveFailed
          ? _show(_Notice.lostDraft, lostDraftMessage(d))
          : _show(_Notice.emptyDraft, emptyDraftMessage(d)));
      return;
    }
    final target = _tunes.where((t) => t.id == d.appendTo).firstOrNull;
    final t = target != null
        ? TuneEdits.appendTake(target, result.score).copyWith(interrupted: true)
        : Tune(
            id: '${d.startedAt.microsecondsSinceEpoch}-recovered',
            name: Tune.defaultName(d.startedAt),
            createdAt: d.startedAt,
            score: result.score,
            interrupted: true,
          );
    // If the idea can't be saved either, keep the draft for the next launch.
    if (await _commit(t)) {
      widget.drafts.clear();
      setState(() => _show(_Notice.recovered, recoveredMessage(t.name, d)));
    }
    _name.text = t.name;
  }

  void _show(_Notice n, String message) {
    _notice = n;
    _message = message;
  }

  // ---- Saving -------------------------------------------------------------

  /// Puts [t] on screen and in the list, then saves it. False if it
  /// couldn't be saved.
  Future<bool> _commit(Tune t) async {
    setState(() {
      _current = t;
      _tunes = [t, ..._tunes.where((x) => x.id != t.id)]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    });
    try {
      await widget.store.save(t);
      if (mounted && _notice == _Notice.notSaved) setState(() => _show(_Notice.none, ''));
      return true;
    } on StoreException {
      if (mounted) setState(() => _show(_Notice.notSaved, notSavedMessage));
      return false;
    }
  }

  /// Saves the take so far as a draft. Called every second while recording
  /// and whenever the app is hidden.
  void _saveDraft() {
    final started = _draftStarted;
    if (!_recording || started == null) return;
    final d = Draft(startedAt: started, appendTo: _appending ? _current?.id : null, frames: List.of(_frames));
    try {
      widget.drafts.save(d);
      if (_draftFailing && mounted) {
        setState(() {
          _draftFailing = false;
          if (_notice == _Notice.draftFailing) _show(_Notice.none, '');
        });
      }
    } on StoreException {
      widget.drafts.markFailed(d);
      if (!_draftFailing && mounted) {
        setState(() {
          _draftFailing = true;
          _show(_Notice.draftFailing, draftFailingMessage);
        });
      }
    }
  }

  // ---- Recording ----------------------------------------------------------

  Future<void> _start({bool append = false}) async {
    // Only a new idea counts toward the free plan; adding to one never does.
    final now = widget.now();
    if (!(append && _current != null) && !Plan.canStartNew(_tunes, now)) {
      setState(() => _show(_Notice.limit, limitMessage(now)));
      return;
    }
    await _stopPlayback();
    _frames.clear();
    setState(() {
      _explained = null;
      _recording = true;
      _appending = append && _current != null;
      if (!_appending) _current = null;
      _editing = false;
      _stepping = false;
      _selected = null;
      _elapsed = 0;
      _draftStarted = widget.now();
      _draftFailing = false;
      _show(_Notice.none, '');
    });
    // Saved straight away, so even a take cut off in its first second is
    // known about on the next launch.
    _saveDraft();
    _sub = widget.recorder.start().listen(
      (f) {
        _frames.add(f);
        if (f.t.floor() != _elapsed.floor()) {
          setState(() => _elapsed = f.t);
          _saveDraft();
        }
        _elapsed = f.t;
      },
      onError: (Object e) {
        _sub?.cancel();
        setState(() {
          _recording = false;
          _show(_Notice.micError, micMessages[e is MicException ? e.problem : MicProblem.unavailable]!);
        });
      },
    );
  }

  Future<void> _stop() async {
    // Not awaited: once the stream has finished, its cancel future may never
    // complete, and the frames collected so far are all that's needed.
    unawaited(_sub?.cancel());
    _sub = null;
    await widget.recorder.stop();
    final result = widget.transcriber.fromFrames(List.of(_frames));
    final appendTo = _appending ? _current : null;
    setState(() {
      _recording = false;
      _appending = false;
    });
    switch (result) {
      case Transcribed(:final score):
        final bool saved;
        if (appendTo != null) {
          saved = await _commit(TuneEdits.appendTake(appendTo, score));
        } else {
          final now = widget.now();
          saved = await _commit(Tune(
            id: '${now.microsecondsSinceEpoch}-${_tunes.length}',
            name: Tune.defaultName(now),
            createdAt: now,
            score: score,
          ));
        }
        // Until the idea itself is saved, the draft is the only copy.
        if (saved) widget.drafts.clear();
        _name.text = _current!.name;
      case Unreliable(:final reason):
        widget.drafts.clear();
        setState(() => _show(_Notice.unreliable, unreliableMessages[reason]!));
    }
  }

  // ---- Reading and playing ------------------------------------------------

  Future<void> _open(Tune t) async {
    if (_recording) return;
    await _stopPlayback();
    setState(() {
      _current = t;
      _explained = null;
      _editing = false;
      _selected = null;
      // A tune part-way through its steps opens at the step left off on.
      _stepping = Practice.inProgress(t);
      _resumed = _stepping;
      if (const [_Notice.unreliable, _Notice.micError, _Notice.recovered, _Notice.emptyDraft, _Notice.limit].contains(_notice)) {
        _show(_Notice.none, '');
      }
    });
    _name.text = t.name;
  }

  /// What's on the staff: the whole tune, or just the current step.
  Score? get _shownScore {
    final t = _current;
    if (t == null) return null;
    return _stepping ? Practice.slice(t.score, Practice.current(t)) : t.score;
  }

  Future<void> _togglePlayback() async {
    if (_playing != null) return _stopPlayback();
    final s = _shownScore;
    if (s == null) return;
    setState(() => _playingEvent = null);
    _playing = widget.player.play(PlaybackPlan.of(s)).listen(
          (i) => setState(() => _playingEvent = i),
          onDone: () {
            if (mounted) {
              setState(() {
                _playing = null;
                _playingEvent = null;
              });
            }
          },
        );
    setState(() {});
  }

  Future<void> _stopPlayback() async {
    final p = _playing;
    if (p == null) return;
    _playing = null;
    unawaited(p.cancel());
    await widget.player.stop();
    if (mounted) setState(() => _playingEvent = null);
  }

  // ---- Sharing ------------------------------------------------------------

  /// Saves the tune as a standard MusicXML file for anyone's notation app.
  void _export() {
    final t = _current;
    if (t == null) return;
    try {
      widget.saver.save(MusicXml.fileName(t), MusicXml.of(t), mimeType: 'application/vnd.recordare.musicxml+xml');
      if (_notice == _Notice.exportFailed) setState(() => _show(_Notice.none, ''));
    } catch (_) {
      setState(() => _show(_Notice.exportFailed, exportFailedMessage));
    }
  }

  // ---- Learning in steps --------------------------------------------------

  /// Saves a change to the tune's step progress, with playback stopped
  /// since the staff is about to show a different part.
  Future<void> _practice(Tune Function(Tune) change) async {
    final t = _current;
    if (t == null) return;
    await _stopPlayback();
    setState(() => _resumed = false);
    await _commit(change(t));
  }

  void _toggleSteps() {
    unawaited(_stopPlayback());
    setState(() {
      _stepping = !_stepping;
      _resumed = false;
      _editing = false;
      _selected = null;
    });
  }

  // ---- Updating -----------------------------------------------------------

  Future<void> _rename(String name) async {
    final t = _current;
    if (t == null) return;
    final next = TuneEdits.rename(t, name);
    _name.text = next.name;
    if (next.name != t.name) await _commit(next);
  }

  Future<void> _shift(int semitones) async {
    final t = _current, sel = _selected;
    if (t == null || sel == null) return;
    final midi = (t.score.pitches[sel] + semitones).clamp(21, 108);
    await _commit(TuneEdits.setPitch(t, sel, midi));
  }

  // ---- Deleting -----------------------------------------------------------

  Future<void> _deleteBar(int bar) async {
    final t = _current;
    if (t == null) return;
    await _stopPlayback();
    setState(() => _selected = null);
    await _commit(TuneEdits.deleteBar(t, bar));
  }

  Future<void> _deleteTune() async {
    final t = _current;
    if (t == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete “${t.name}”?'),
        content: const Text('This can’t be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            key: const Key('confirm-delete'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _stopPlayback();
    await widget.store.delete(t.id);
    setState(() {
      _tunes = _tunes.where((x) => x.id != t.id).toList();
      _current = null;
      _editing = false;
      _selected = null;
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _sub?.cancel();
    _playing?.cancel();
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  // ---- Layout -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 820;
            final library = _Library(tunes: _tunes, current: _current, onOpen: _open, now: widget.now());
            final main = _main(context);
            final header = Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: Text('TuneScrawl', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: c.ink)),
            );
            if (wide) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(width: 260, child: SingleChildScrollView(child: library)),
                        VerticalDivider(width: 1, color: c.hair),
                        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(24, 24, 24, 40), children: main)),
                      ],
                    ),
                  ),
                ],
              );
            }
            return ListView(
              padding: const EdgeInsets.only(bottom: 40),
              children: [
                header,
                Padding(padding: const EdgeInsets.fromLTRB(16, 20, 16, 24), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: main)),
                Divider(height: 1, color: c.hair),
                library,
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _main(BuildContext context) {
    final c = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final t = _current;
    final s = t?.score;
    final showTune = t != null && (!_recording || _appending);

    return [
      if (!showTune)
        Text(
          'Got a tune in your head? Hum it.',
          style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w500, color: c.ink, letterSpacing: -0.5),
        )
      else ...[
        TextField(
          key: const Key('tune-name'),
          controller: _name,
          focusNode: _nameFocus,
          onSubmitted: _rename,
          style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w500, color: c.ink, letterSpacing: -0.5),
          decoration: const InputDecoration(border: InputBorder.none, isDense: true, labelText: null, hintText: 'Name this idea'),
        ),
        const SizedBox(height: 4),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('${s!.noteCount} notes · ${TuneEdits.barCount(s)} ', style: text.bodyMedium?.copyWith(color: c.inkSoft)),
            Term(TuneEdits.barCount(s) == 1 ? 'bar' : 'bars',
                entry: 'bar', key: const Key('term-bar'), style: text.bodyMedium?.copyWith(color: c.inkSoft)),
            Text(' · about ${s.bpm} ', style: text.bodyMedium?.copyWith(color: c.inkSoft)),
            Term('beats a minute', key: const Key('term-bpm'), style: text.bodyMedium?.copyWith(color: c.inkSoft)),
          ],
        ),
        if (t.interrupted)
          Text('Interrupted: recovered from a recording that didn’t reach stop.',
              key: const Key('interrupted-label'), style: text.bodyMedium?.copyWith(color: c.record)),
        if (!_recording) ...[
          const SizedBox(height: 6),
          _SurenessLine(score: s),
        ],
      ],
      const SizedBox(height: 20),
      _Sheet(
        score: showTune ? _shownScore : null,
        listening: _recording,
        highlight: _playingEvent ?? (_editing && _selected != null && s != null ? EditPanel.notesOf(s)[_selected!].event : null),
        firstBar: _stepping && t != null ? Practice.barsOf(t.score, Practice.current(t)).$1 : 1,
        onExplain: (key) => setState(() => _explained = key),
      ),
      if (_explained != null) ...[
        const SizedBox(height: 12),
        _Explanation(entry: _explained!, onClose: () => setState(() => _explained = null)),
      ],
      const SizedBox(height: 20),
      if (_notice != _Notice.none) ...[
        _NoticeBox(
          title: switch (_notice) {
            _Notice.unreliable => 'No notes written for this take',
            _Notice.micError => 'Microphone problem',
            _Notice.notSaved => 'Not saved',
            _Notice.unreadableLibrary => 'Saved ideas couldn’t be read',
            _Notice.draftFailing => 'Draft not saving',
            _Notice.recovered => 'Recovered an interrupted recording',
            _Notice.lostDraft => 'Idea not saved',
            _Notice.emptyDraft => 'Nothing to recover',
            _Notice.limit => 'Free plan limit reached',
            _Notice.exportFailed => 'Not exported',
            _Notice.none => '',
          },
          message: _message,
        ),
        const SizedBox(height: 20),
      ],
      Row(
        children: [
          _RecordButton(recording: _recording, onPressed: _recording ? _stop : _start),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _recording
                      ? '${_appending ? 'Adding' : 'Recording'} ${_clock(_elapsed)}'
                      : t == null
                          ? 'Record an idea'
                          : 'Record another idea',
                  style: text.titleLarge?.copyWith(color: c.ink, fontWeight: FontWeight.w500),
                ),
                Text(
                  _recording
                      ? '${_draftFailing ? '' : 'Saved as you go. '}Press stop when you’re done to see the notes.'
                      : 'Hum, sing, or play one note at a time. There’s nothing to set up.',
                  style: text.bodyMedium?.copyWith(color: c.inkSoft),
                ),
              ],
            ),
          ),
        ],
      ),
      if (showTune && !_recording) ...[
        const SizedBox(height: 20),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!_stepping)
              OutlinedButton(
                key: const Key('play'),
                onPressed: _togglePlayback,
                child: Text(_playing != null ? 'Stop' : 'Play notes'),
              ),
            OutlinedButton(
              key: const Key('steps'),
              onPressed: _toggleSteps,
              child: Text(_stepping ? 'Show whole tune' : 'Learn it in steps'),
            ),
            OutlinedButton(
              key: const Key('add-more'),
              onPressed: () => _start(append: true),
              child: Text(t.interrupted ? 'Keep recording' : 'Add to this tune'),
            ),
            if (t.interrupted)
              OutlinedButton(
                key: const Key('keep-as-is'),
                onPressed: () => _commit(t.copyWith(interrupted: false)),
                child: const Text('Keep as it is'),
              ),
            OutlinedButton(
              key: const Key('edit'),
              onPressed: () {
                unawaited(_stopPlayback());
                setState(() {
                  _editing = !_editing;
                  _stepping = false;
                  _selected = null;
                });
              },
              child: Text(_editing ? 'Done editing' : 'Edit notes'),
            ),
            OutlinedButton(key: const Key('export'), onPressed: _export, child: const Text('Export sheet music')),
            TextButton(key: const Key('delete-tune'), onPressed: _deleteTune, child: const Text('Delete idea')),
          ],
        ),
        if (_stepping) ...[
          const SizedBox(height: 16),
          StepsPanel(
            tune: t,
            playing: _playing != null,
            resumed: _resumed,
            onPlay: _togglePlayback,
            onDone: () => _practice((t) => Practice.markDone(t, Practice.current(t))),
            onGoTo: (i) => _practice((t) => Practice.goTo(t, i)),
            onRestart: () => _practice(Practice.restart),
          ),
        ],
        if (_editing) ...[
          const SizedBox(height: 16),
          EditPanel(
            score: s!,
            selected: _selected,
            onSelect: (i) => setState(() => _selected = i),
            onShift: _shift,
            onDeleteBar: _deleteBar,
          ),
        ],
      ],
    ];
  }
}

class _Library extends StatelessWidget {
  const _Library({required this.tunes, required this.current, required this.onOpen, required this.now});

  final List<Tune> tunes;
  final Tune? current;
  final ValueChanged<Tune> onOpen;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 24, 12, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text('Your ideas', style: text.titleSmall?.copyWith(color: c.ink, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 8),
          if (tunes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text('Every idea you record is saved here automatically.',
                  style: text.bodySmall?.copyWith(color: c.inkSoft)),
            ),
          for (final t in tunes)
            Material(
              color: current?.id == t.id ? c.sheet : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              child: InkWell(
                key: Key('tune-${t.id}'),
                borderRadius: BorderRadius.circular(6),
                onTap: () => onOpen(t),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium?.copyWith(color: c.ink, fontWeight: FontWeight.w600)),
                      Text(_bars(t), style: text.bodySmall?.copyWith(color: c.inkSoft)),
                    ],
                  ),
                ),
              ),
            ),
          // The plan sits apart from the ideas, so nothing about paying is
          // mixed in with the free core (Story 8).
          const SizedBox(height: 16),
          Divider(height: 1, color: c.hair),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'Free plan: ${Plan.usedThisMonth(tunes, now)} of ${Plan.freeIdeasPerMonth} new ideas this month. '
              'Opening, playing, editing and exporting are always free.',
              key: const Key('plan-usage'),
              style: text.bodySmall?.copyWith(color: c.inkSoft),
            ),
          ),
        ],
      ),
    );
  }

  static String _bars(Tune t) {
    final n = TuneEdits.barCount(t.score);
    final steps = Practice.stepCount(t.score);
    return [
      n == 1 ? '1 bar' : '$n bars',
      if (t.stepsDone.isNotEmpty) '${t.stepsDone.length} of $steps steps learned',
      if (t.interrupted) 'Interrupted',
    ].join(' · ');
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.score, required this.listening, this.highlight, this.firstBar = 1, this.onExplain});

  final Score? score;
  final bool listening;
  final int? highlight;

  /// Number of the first bar shown: later than 1 when showing one step.
  final int firstBar;

  /// Called with the glossary entry for whatever symbol was tapped.
  final ValueChanged<String>? onExplain;

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    final s = score;
    final label = s == null
        ? (listening ? 'Staff, listening' : 'Empty staff')
        : 'Sheet music, ${s.noteCount} notes in ${s.clef.name} clef';
    return Container(
      decoration: BoxDecoration(
        color: c.sheet,
        border: Border.all(color: c.hair),
        borderRadius: BorderRadius.circular(4),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final width = StaffPainter.widthFor(s).clamp(box.maxWidth, double.infinity);
          return Stack(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Semantics(
                  label: label,
                  image: true,
                  child: GestureDetector(
                    key: const Key('staff'),
                    onTapUp: (d) {
                      final entry = StaffPainter.elementAt(s, d.localPosition);
                      if (entry != null) onExplain?.call(entry);
                    },
                    child: CustomPaint(
                      size: Size(width, StaffPainter.height),
                      painter: StaffPainter(
                        score: s,
                        ink: c.ink,
                        inkSoft: c.inkSoft,
                        rule: c.rule,
                        highlight: highlight,
                        accent: c.action,
                        firstBar: firstBar,
                        doubtful: s == null ? const {} : Confidence.doubtfulBars(s).toSet(),
                        doubtColor: c.doubt,
                      ),
                    ),
                  ),
                ),
              ),
              if (s == null)
                Positioned(
                  left: 92,
                  bottom: 14,
                  child: Text(
                    listening ? 'Listening…' : 'Your notes will be written here.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.inkSoft),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _NoticeBox extends StatelessWidget {
  const _NoticeBox({required this.title, required this.message});

  final String title, message;

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        decoration: BoxDecoration(
          color: c.sheet,
          border: Border(left: BorderSide(color: c.record, width: 3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: text.titleSmall?.copyWith(color: c.ink, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(message, style: text.bodyMedium?.copyWith(color: c.ink)),
          ],
        ),
      ),
    );
  }
}

class _RecordButton extends StatelessWidget {
  const _RecordButton({required this.recording, required this.onPressed});

  final bool recording;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    return Semantics(
      container: true,
      button: true,
      label: recording ? 'Stop and write it down' : 'Record an idea',
      onTap: onPressed,
      excludeSemantics: true,
      child: Material(
        color: c.record,
        shape: const CircleBorder(),
        child: InkWell(
          key: const Key('record-button'),
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 76,
            height: 76,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: recording ? 24 : 26,
                height: recording ? 24 : 26,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(recording ? 4 : 13),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Story 6: how sure TuneScrawl is of the whole take, and which bars to
/// check, in plain words.
class _SurenessLine extends StatelessWidget {
  const _SurenessLine({required this.score});

  final Score score;

  /// e.g. "Bar 3", "Bars 3 and 5", "Bars 1, 2 and 4".
  static String barList(List<int> bars) {
    final n = [for (final b in bars) '${b + 1}'];
    if (n.length == 1) return 'Bar ${n.single}';
    return 'Bars ${n.sublist(0, n.length - 1).join(', ')} and ${n.last}';
  }

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    final style = Theme.of(context).textTheme.bodyMedium;
    final doubt = Confidence.doubtfulBars(score);
    final sure = Confidence.sureness(score);
    final (icon, color, lead) = switch (sure) {
      Sureness.sure => (Icons.check_circle_outline, c.inkSoft, 'TuneScrawl is sure of every bar.'),
      Sureness.mostlySure => (Icons.help_outline, c.doubt, 'Mostly sure.'),
      Sureness.unsure => (Icons.help_outline, c.doubt, 'Not sure of much of this take.'),
    };
    return Semantics(
      container: true,
      child: Row(
        key: const Key('sureness'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 1, right: 6), child: Icon(icon, size: 18, color: color)),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(lead, style: style?.copyWith(color: sure == Sureness.sure ? c.inkSoft : c.ink)),
                if (doubt.isNotEmpty) ...[
                  Text(' ${barList(doubt)} ${doubt.length == 1 ? 'is' : 'are'} marked ', style: style?.copyWith(color: c.ink)),
                  Term('check', key: const Key('term-check'), style: style?.copyWith(color: c.doubt, fontWeight: FontWeight.w700)),
                  Text(': play ${doubt.length == 1 ? 'it' : 'them'} back to hear if the notes are right.',
                      style: style?.copyWith(color: c.ink)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Story 7: what the tapped staff symbol means, in plain words.
class _Explanation extends StatelessWidget {
  const _Explanation({required this.entry, required this.onClose});

  final String entry;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final known = Glossary.entries.containsKey(entry);
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('explanation'),
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 12),
        decoration: BoxDecoration(color: c.sheet, border: Border(left: BorderSide(color: c.action, width: 3))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (known)
                    Text(entry[0].toUpperCase() + entry.substring(1),
                        style: text.titleSmall?.copyWith(color: c.ink, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(Glossary.explain(entry), style: text.bodyMedium?.copyWith(color: c.ink)),
                ],
              ),
            ),
            IconButton(
              key: const Key('close-explanation'),
              tooltip: 'Close',
              icon: Icon(Icons.close, size: 18, color: c.inkSoft),
              onPressed: onClose,
            ),
          ],
        ),
      ),
    );
  }
}

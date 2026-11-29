import 'dart:async';

import 'package:flutter/material.dart';

import '../audio/note_player.dart';
import '../audio/playback_plan.dart';
import '../audio/recorder.dart';
import '../library/draft_store.dart';
import '../library/file_saver.dart';
import '../library/midi_file.dart';
import '../library/music_xml.dart';
import '../library/plan.dart';
import '../library/practice.dart';
import '../library/tune.dart';
import '../library/tune_edits.dart';
import '../library/tune_store.dart';
import '../transcription/pitch_frame.dart';
import '../transcription/transcriber.dart';
import 'aero.dart';
import 'edit_panel.dart';
import 'glossary.dart';
import 'palette.dart';
import 'pdf_score.dart';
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

  /// The frame heard most recently, for the "now hearing" readout and the
  /// level meter. A notifier, so 30 frames a second redraw only those.
  final _heard = ValueNotifier<PitchFrame?>(null);

  /// What the take so far would be written as, refreshed every second
  /// while recording, so notes appear as they are sung.
  Score? _liveScore;

  /// The finished take's loudness, for the level meter, and which idea it
  /// belongs to.
  List<double> _levels = const [];
  String? _levelsFor;

  bool _micProblem = false;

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
      _liveScore = null;
      _show(_Notice.none, '');
    });
    _heard.value = null;
    // Saved straight away, so even a take cut off in its first second is
    // known about on the next launch.
    _saveDraft();
    _sub = widget.recorder.start().listen(
      (f) {
        _frames.add(f);
        _heard.value = f;
        if (f.t.floor() != _elapsed.floor()) {
          final live = widget.transcriber.fromFrames(_frames);
          setState(() {
            _elapsed = f.t;
            _micProblem = false;
            if (live is Transcribed) _liveScore = live.score;
          });
          _saveDraft();
        }
        _elapsed = f.t;
      },
      onError: (Object e) {
        _sub?.cancel();
        setState(() {
          _recording = false;
          _micProblem = true;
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
    _heard.value = null;
    setState(() {
      _recording = false;
      _appending = false;
      _liveScore = null;
      _levels = LevelMeter.fromRms([for (final f in _frames) f.rms]);
      _levelsFor = null;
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
        setState(() => _levelsFor = _current!.id);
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

  /// Saves the tune as a file: MusicXML for notation apps, MIDI for music
  /// apps and keyboards, or PDF to print.
  void _export(_ExportKind kind) {
    final t = _current;
    if (t == null) return;
    try {
      switch (kind) {
        case _ExportKind.musicXml:
          widget.saver.save(MusicXml.fileName(t), MusicXml.of(t), mimeType: 'application/vnd.recordare.musicxml+xml');
        case _ExportKind.midi:
          widget.saver.saveBytes(MidiFile.fileName(t), MidiFile.of(t), mimeType: 'audio/midi');
        case _ExportKind.pdf:
          widget.saver.saveBytes(PdfScore.fileName(t), PdfScore.of(t), mimeType: 'application/pdf');
      }
      if (_notice == _Notice.exportFailed) setState(() => _show(_Notice.none, ''));
    } catch (_) {
      setState(() => _show(_Notice.exportFailed, exportFailedMessage));
    }
  }

  /// Faster or slower by [delta] beats a minute, for playback and export.
  Future<void> _setTempo(int delta) async {
    final t = _current;
    if (t == null) return;
    await _stopPlayback();
    await _commit(TuneEdits.setTempo(t, t.score.bpm + delta));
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

  /// Rewrites the tune in another key signature. It sounds the same, so
  /// playback carries on.
  Future<void> _setKeySignature(int fifths) async {
    final t = _current;
    if (t == null) return;
    await _commit(TuneEdits.setKeySignature(t, fifths));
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
    _heard.dispose();
    _sub?.cancel();
    _playing?.cancel();
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }


  // ---- Layout -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AeroBackdrop(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final roomy = box.maxWidth >= 720;
              return SingleChildScrollView(
                padding: roomy ? const EdgeInsets.fromLTRB(44, 36, 44, 64) : const EdgeInsets.fromLTRB(12, 16, 12, 40),
                child: AeroWindow(
                  title: 'TuneScrawl',
                  status: _statusBar(context),
                  child: Padding(
                    padding: roomy ? const EdgeInsets.fromLTRB(36, 32, 36, 36) : const EdgeInsets.fromLTRB(16, 20, 16, 24),
                    child: LayoutBuilder(
                      builder: (context, inner) {
                        final main = Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: _main(context),
                        );
                        final ideas = _Library(tunes: _tunes, current: _current, onOpen: _open);
                        if (inner.maxWidth >= 1000) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: main),
                              const SizedBox(width: 40),
                              SizedBox(width: 320, child: ideas),
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [main, const SizedBox(height: 32), ideas],
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _statusBar(BuildContext context) {
    final c = Palette.of(context);
    final (led, mic) = _micProblem
        ? (c.record, 'Microphone problem')
        : _recording
            ? (c.record, 'Listening')
            : (const Color(0xFF3FB52F), 'Microphone ready');
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 4,
      children: [
        Row(mainAxisSize: MainAxisSize.min, children: [Led(color: led, size: 10), const SizedBox(width: 8), Text(mic)]),
        // The plan sits apart from the ideas, so nothing about paying is
        // mixed in with the free core (Story 8).
        Text(
          'Free plan: ${Plan.usedThisMonth(_tunes, widget.now())} of ${Plan.freeIdeasPerMonth} new ideas this month. '
          'Opening, playing, editing and exporting are always free.',
          key: const Key('plan-usage'),
        ),
      ],
    );
  }

  List<Widget> _main(BuildContext context) {
    final c = Palette.of(context);
    final t = _current;
    final s = t?.score;
    final showTune = t != null && (!_recording || _appending);
    final shown = showTune ? _shownScore : (_recording ? _liveScore : null);

    final status = _recording
        ? 'Listening'
        : showTune
            ? '${s!.noteCount} notes · ${_clock(s.totalUnits * s.unitSeconds)}'
            : 'Ready when you are';

    final card = Container(
      decoration: scoreCardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(_pad, 22, _pad, 0),
            child: () {
              final name = showTune
                  ? TextField(
                      key: const Key('tune-name'),
                      controller: _name,
                      focusNode: _nameFocus,
                      onSubmitted: _rename,
                      style: aeroHeading(context, size: _narrow ? 24 : 30),
                      decoration: const InputDecoration(border: InputBorder.none, isDense: true, hintText: 'Name this idea'),
                    )
                  : Text('New idea', style: aeroHeading(context, size: _narrow ? 24 : 30));
              final chip = StatusChip(text: status, live: _recording);
              // On a phone the status goes under the name, leaving the name
              // the whole width.
              return _narrow
                  ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [name, const SizedBox(height: 8), chip])
                  : Row(children: [Expanded(child: name), const SizedBox(width: 16), chip]);
            }(),
          ),
          if (showTune && (t.interrupted || !_recording))
            Padding(
              padding: EdgeInsets.fromLTRB(_pad, 8, _pad, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (t.interrupted)
                    Text('Interrupted: recovered from a recording that didn’t reach stop.',
                        key: const Key('interrupted-label'), style: TextStyle(fontSize: 14, color: c.record)),
                  if (!_recording) _SurenessLine(score: s!),
                ],
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(_pad, 16, _pad, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Sheet(
                  score: shown,
                  listening: _recording,
                  highlight: _playingEvent ??
                      (_editing && _selected != null && s != null ? EditPanel.notesOf(s)[_selected!].event : null),
                  newest: _recording && !showTune && shown != null ? _lastNote(shown) : null,
                  playhead: _playingEvent != null,
                  firstBar: _stepping && t != null ? Practice.barsOf(t.score, Practice.current(t)).$1 : 1,
                  onExplain: (key) => setState(() => _explained = key),
                ),
                if (!showTune || _recording)
                  Padding(
                    padding: const EdgeInsets.only(left: 88, top: 2, bottom: 6),
                    child: Text(
                      _recording ? 'Writing notes as you go. One note at a time works best.' : 'Your notes will be written here.',
                      style: TextStyle(fontSize: 14, color: c.muted),
                    ),
                  ),
                if (_explained != null) ...[
                  const SizedBox(height: 8),
                  _Explanation(entry: _explained!, onClose: () => setState(() => _explained = null)),
                ],
              ],
            ),
          ),
          if (showTune && !_recording) ...[_scoreFoot(context, t), _actions(t)],
        ],
      ),
    );

    return [
      card,
      if (showTune && !_recording && _stepping) ...[
        const SizedBox(height: 24),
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
      if (showTune && !_recording && _editing) ...[
        const SizedBox(height: 24),
        EditPanel(
          score: s!,
          selected: _selected,
          onSelect: (i) => setState(() => _selected = i),
          onShift: _shift,
          onDeleteBar: _deleteBar,
        ),
      ],
      if (_notice != _Notice.none) ...[
        const SizedBox(height: 24),
        _NoticeBox(title: _noticeTitle, message: _message),
      ],
      const SizedBox(height: 24),
      _recorderPanel(context, showTune: showTune),
    ];
  }

  /// Phone width: tighter margins and stacked headers, as in the design.
  bool get _narrow => MediaQuery.sizeOf(context).width < 720;
  double get _pad => _narrow ? 16 : 32;

  String get _noticeTitle => switch (_notice) {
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
      };

  /// Index of the last note event in [s], the one just heard.
  static int? _lastNote(Score s) {
    for (var i = s.events.length - 1; i >= 0; i--) {
      if (s.events[i].isNote) return i;
    }
    return null;
  }

  /// Play, tempo, key, length and export: the strip under the sheet music.
  Widget _scoreFoot(BuildContext context, Tune t) {
    final c = Palette.of(context);
    final s = t.score;
    final key = KeyFinder.of(s);
    final bars = TuneEdits.barCount(s);
    final big = TextStyle(fontSize: 38, fontWeight: FontWeight.w300, height: 1, color: c.ink);
    final unit = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 1, color: c.muted);

    Widget field(String label, Widget value) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [FieldLabel(label), const SizedBox(height: 6), value],
        );
    Widget round(Key k, IconData icon, String tip, VoidCallback? onTap) => SizedBox(
          width: 44,
          height: 44,
          child: Tooltip(
            message: tip,
            child: OutlinedButton(
              key: k,
              onPressed: onTap,
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(EdgeInsets.zero),
                shape: WidgetStatePropertyAll(CircleBorder()),
              ),
              child: Icon(icon, size: 18, semanticLabel: tip),
            ),
          ),
        );
    Widget amount(Widget number, Widget word) => Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [number, const SizedBox(width: 6), word],
        );

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF2F9FD), Color(0xFFD8EAF5)],
        ),
        border: Border(top: BorderSide(color: c.hair)),
      ),
      padding: EdgeInsets.fromLTRB(_pad, 20, _pad, 16),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 28,
        runSpacing: 20,
        children: [
          SizedBox(
            height: 54,
            child: FilledButton.icon(
              key: const Key('play'),
              onPressed: _togglePlayback,
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 30)),
                textStyle: WidgetStatePropertyAll(TextStyle(fontFamily: 'Roboto', fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              icon: Icon(_playing != null ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 24),
              label: Text(_playing != null ? 'Stop' : 'Play'),
            ),
          ),
          field(
            'Tempo',
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                round(const Key('slower'), Icons.remove, 'Slower', s.bpm > TuneEdits.minBpm ? () => _setTempo(-4) : null),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 92),
                  child: Center(
                    widthFactor: 1,
                    child: amount(
                      Text('${s.bpm}', key: const Key('bpm'), style: big),
                      Term('BPM', entry: 'beats a minute', key: const Key('term-bpm'), style: unit),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                round(const Key('faster'), Icons.add, 'Faster', s.bpm < TuneEdits.maxBpm ? () => _setTempo(4) : null),
              ],
            ),
          ),
          if (key != null)
            field(
              'Key',
              SizedBox(
                height: 44,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  widthFactor: 1,
                  child: amount(
                    _keyMenu(t, key, big),
                    Term(key.mode, entry: 'key', key: const Key('term-key'), style: big.copyWith(fontSize: 18)),
                  ),
                ),
              ),
            ),
          field(
            'Length',
            SizedBox(
              height: 44,
              child: Align(
                alignment: Alignment.bottomLeft,
                widthFactor: 1,
                child: amount(
                  Text('$bars', style: big),
                  Term(bars == 1 ? 'bar' : 'bars', entry: 'bar', key: const Key('term-bar'), style: big.copyWith(fontSize: 18)),
                ),
              ),
            ),
          ),
          field(
            'Export',
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(key: const Key('export'), onPressed: () => _export(_ExportKind.musicXml), child: const Text('MusicXML')),
                OutlinedButton(key: const Key('export-midi'), onPressed: () => _export(_ExportKind.midi), child: const Text('MIDI')),
                OutlinedButton(key: const Key('export-pdf'), onPressed: () => _export(_ExportKind.pdf), child: const Text('PDF')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The key's name, big, as a menu: tap it to write the tune with another
  /// key signature. With none chosen it names the key the tune sounds in;
  /// once one is, it names that one, major or minor as the tune sounds.
  Widget _keyMenu(Tune t, MusicKey heard, TextStyle big) {
    final c = Palette.of(context);
    final fifths = t.score.fifths;
    final suggested = KeySignature.of(heard);
    final name = fifths == 0
        ? heard.tonicName
        : heard.major
            ? KeySignature.majorName(fifths)
            : KeySignature.minorName(fifths);
    return PopupMenuButton<int>(
      key: const Key('key-menu'),
      tooltip: 'Change the key signature',
      initialValue: fifths,
      onSelected: (f) {
        if (f != fifths) unawaited(_setKeySignature(f));
      },
      itemBuilder: (context) => [
        for (var f = -KeySignature.most; f <= KeySignature.most; f++)
          PopupMenuItem(
            key: Key('key-$f'),
            value: f,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(width: 28, child: f == fifths ? const Icon(Icons.check, size: 18) : null),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${KeySignature.majorName(f)} major / ${KeySignature.minorName(f)} minor'),
                    Text(
                      KeySignature.countName(f) + (f == suggested ? ' · sounds like this' : ''),
                      style: TextStyle(color: c.muted, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(name, key: const Key('music-key'), style: big),
          Icon(Icons.arrow_drop_down, color: c.muted, size: 20),
        ],
      ),
    );
  }

  /// Everything else you can do with the idea.
  Widget _actions(Tune t) => Container(
        padding: EdgeInsets.fromLTRB(_pad, 4, _pad, 20),
        color: const Color(0xFFD8EAF5),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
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
            TextButton(key: const Key('delete-tune'), onPressed: _deleteTune, child: const Text('Delete idea')),
          ],
        ),
      );

  Widget _recorderPanel(BuildContext context, {required bool showTune}) {
    final c = Palette.of(context);
    final title = _recording
        ? '${_appending ? 'Adding' : 'Recording'} ${_clock(_elapsed)}'
        : showTune
            ? 'Record another idea'
            : 'Record an idea';
    final sub = _recording
        ? '${_draftFailing ? '' : 'Saved as you go. '}Press stop when you’re done to see the notes.'
        : 'Hum, sing, or play one note at a time. There’s nothing to set up.';
    final orb = RecordOrb(
      recording: _recording,
      onPressed: _recording ? _stop : _start,
      label: _recording ? 'Stop recording' : 'Start recording',
    );
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: aeroHeading(context, size: 32)),
        const SizedBox(height: 8),
        Text(sub, style: TextStyle(fontSize: 15, height: 1.5, color: c.inkSoft)),
      ],
    );
    final finished = !_recording && _levels.isNotEmpty && _levelsFor != null && _levelsFor == _current?.id;
    final readout = ValueListenableBuilder<PitchFrame?>(
      valueListenable: _heard,
      builder: (context, f, _) => Readout(midi: f?.midi, recording: _recording, finished: finished),
    );
    final meter = ValueListenableBuilder<PitchFrame?>(
      valueListenable: _heard,
      builder: (context, f, _) => LevelMeter(
        levels: _recording
            ? LevelMeter.fromRms([
                for (final x in _frames.length > LevelMeter.bars ? _frames.sublist(_frames.length - LevelMeter.bars) : _frames)
                  x.rms,
              ])
            : (finished ? _levels : const []),
        live: _recording,
      ),
    );

    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
      child: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth >= 760) {
            return Row(
              children: [
                orb,
                const SizedBox(width: 28),
                SizedBox(width: 250, child: copy),
                const SizedBox(width: 28),
                readout,
                const SizedBox(width: 28),
                Expanded(child: meter),
              ],
            );
          }
          return Wrap(
            spacing: 28,
            runSpacing: 20,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              orb,
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 300), child: copy),
              readout,
              SizedBox(width: box.maxWidth, child: meter),
            ],
          );
        },
      ),
    );
  }
}

enum _ExportKind { musicXml, midi, pdf }

class _Library extends StatelessWidget {
  const _Library({required this.tunes, required this.current, required this.onOpen});

  final List<Tune> tunes;
  final Tune? current;
  final ValueChanged<Tune> onOpen;

  /// e.g. "0:08 · 14 notes · 4 bars", plus learning progress and
  /// "Interrupted" when they apply.
  static String meta(Tune t) {
    final s = t.score;
    final bars = TuneEdits.barCount(s);
    final steps = Practice.stepCount(s);
    return [
      _clock(s.totalUnits * s.unitSeconds),
      s.noteCount == 1 ? '1 note' : '${s.noteCount} notes',
      bars == 1 ? '1 bar' : '$bars bars',
      if (t.stepsDone.isNotEmpty) '${t.stepsDone.length} of $steps steps learned',
      if (t.interrupted) 'Interrupted',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Your ideas', style: aeroHeading(context, size: 32)),
          const SizedBox(height: 6),
          Text('Every idea you record is saved here automatically.',
              style: TextStyle(fontSize: 14, height: 1.5, color: c.inkSoft)),
          const SizedBox(height: 20),
          for (final t in tunes) ...[
            _IdeaCard(tune: t, selected: current?.id == t.id, onTap: () => onOpen(t)),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _IdeaCard extends StatelessWidget {
  const _IdeaCard({required this.tune, required this.selected, required this.onTap});

  final Tune tune;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: Key('tune-${tune.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: selected ? const Color(0xFF4AA6D6) : const Color(0xFFA9C8D9)),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: selected
                  ? const [Color(0xFFE4F6FF), Color(0xFFBDE5F9), Color(0xFFA4D9F4), Color(0xFFC3EBFB)]
                  : const [Color(0xFFFFFFFF), Color(0xFFF6FBFE), Color(0xFFF1F8FC), Color(0xFFEEF7FC)],
              stops: const [0, 0.48, 0.52, 1],
            ),
            boxShadow: const [BoxShadow(color: Color(0x33145078), blurRadius: 3, offset: Offset(0, 1))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MiniStaff(pitches: tune.score.pitches, selected: selected),
              const SizedBox(height: 12),
              Text(tune.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, height: 1.2, color: c.ink)),
              const SizedBox(height: 2),
              Text(_Library.meta(tune), style: TextStyle(fontSize: 13, color: c.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.score,
    required this.listening,
    this.highlight,
    this.newest,
    this.playhead = false,
    this.firstBar = 1,
    this.onExplain,
  });

  final Score? score;
  final bool listening;
  final int? highlight;

  /// The note just heard while recording.
  final int? newest;
  final bool playhead;

  /// Number of the first bar shown: later than 1 when showing one step.
  final int firstBar;

  /// Called with the glossary entry for whatever symbol was tapped.
  final ValueChanged<String>? onExplain;

  @override
  Widget build(BuildContext context) {
    final s = score;
    final label = s == null
        ? (listening ? 'Staff, listening' : 'Empty staff')
        : 'Sheet music, ${s.noteCount} notes in ${s.clef.name} clef';
    return LayoutBuilder(
      builder: (context, box) {
        final width = StaffPainter.widthFor(s).clamp(box.maxWidth, double.infinity);
        return SingleChildScrollView(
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
                painter: aeroStaff(
                  context,
                  score: s,
                  highlight: highlight,
                  newest: newest,
                  playhead: playhead,
                  firstBar: firstBar,
                  doubtful: s == null || listening ? const {} : Confidence.doubtfulBars(s).toSet(),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _NoticeBox extends StatelessWidget {
  const _NoticeBox({required this.title, required this.message});

  final String title, message;

  @override
  Widget build(BuildContext context) {
    final c = Palette.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        decoration: GlassPanel.decoration,
        clipBehavior: Clip.antiAlias,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          decoration: BoxDecoration(border: Border(left: BorderSide(color: c.record, width: 4))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: c.ink)),
              const SizedBox(height: 4),
              Text(message, style: TextStyle(fontSize: 14, height: 1.45, color: c.ink)),
            ],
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
    const style = TextStyle(fontSize: 14);
    final doubt = Confidence.doubtfulBars(score);
    final sure = Confidence.sureness(score);
    final (icon, color, lead) = switch (sure) {
      Sureness.sure => (Icons.check_circle_outline, c.go, 'TuneScrawl is sure of every bar.'),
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
                Text(lead, style: style.copyWith(color: sure == Sureness.sure ? c.inkSoft : c.ink)),
                if (doubt.isNotEmpty) ...[
                  Text(' ${barList(doubt)} ${doubt.length == 1 ? 'is' : 'are'} marked ', style: style.copyWith(color: c.ink)),
                  Term('check', key: const Key('term-check'), style: style.copyWith(color: c.doubt, fontWeight: FontWeight.w700)),
                  Text(': play ${doubt.length == 1 ? 'it' : 'them'} back to hear if the notes are right.',
                      style: style.copyWith(color: c.ink)),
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
    final known = Glossary.entries.containsKey(entry);
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('explanation'),
        decoration: GlassPanel.decoration,
        clipBehavior: Clip.antiAlias,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 12),
          decoration: BoxDecoration(border: Border(left: BorderSide(color: c.action, width: 4))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (known)
                      Text(entry[0].toUpperCase() + entry.substring(1),
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: c.ink)),
                    const SizedBox(height: 2),
                    Text(Glossary.explain(entry), style: TextStyle(fontSize: 14, height: 1.45, color: c.ink)),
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
      ),
    );
  }
}

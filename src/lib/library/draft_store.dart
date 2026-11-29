import 'dart:convert';

import '../transcription/pitch_frame.dart';
import 'draft_store_stub.dart' if (dart.library.js_interop) 'draft_store_web.dart' as platform;
import 'tune_store.dart';

/// A recording that hasn't reached stop yet (Story 5). It keeps the pitch
/// frames heard so far, which is all transcription needs.
class Draft {
  const Draft({required this.startedAt, this.appendTo, this.frames = const [], this.saveFailed = false});

  final DateTime startedAt;

  /// The idea this take was being added to, if any.
  final String? appendTo;
  final List<PitchFrame> frames;

  /// Saving stopped working at some point, so [frames] may be missing the
  /// end of the take, or be empty.
  final bool saveFailed;

  double get seconds => frames.isEmpty ? 0 : frames.last.t;
}

/// Where the draft of the recording in progress is kept. Synchronous on
/// purpose: a save started as the tab is being closed has to finish before
/// it goes.
abstract class DraftStore {
  /// The unfinished recording, or null if there is none.
  Draft? load();

  /// Throws [StoreException] if the draft can't be saved.
  void save(Draft draft);

  /// After [save] fails: leave a small note that this recording isn't being
  /// saved, so the next launch can say so. Never throws.
  void markFailed(Draft draft);

  void clear();

  /// The browser's local storage on web; memory elsewhere.
  factory DraftStore.device() => platform.createDeviceDraftStore();
}

/// Keeps the draft as JSON under two keys: the frames, and a tiny marker
/// written when saving the frames fails. The marker is small enough to fit
/// when the frames no longer do.
class KeyValueDraftStore implements DraftStore {
  KeyValueDraftStore({required this.read, required this.write, required this.remove});

  final String? Function(String key) read;
  final void Function(String key, String value) write;
  final void Function(String key) remove;

  static const String framesKey = 'tunescrawl.draft';
  static const String failedKey = 'tunescrawl.draft.failed';

  @override
  Draft? load() {
    final failed = _decode(read(failedKey));
    final draft = _decode(read(framesKey));
    if (draft == null) return failed;
    return failed == null
        ? draft
        : Draft(startedAt: draft.startedAt, appendTo: draft.appendTo, frames: draft.frames, saveFailed: true);
  }

  @override
  void save(Draft draft) {
    try {
      write(framesKey, jsonEncode(_toJson(draft)));
    } catch (e) {
      throw StoreException('The draft couldn’t be saved ($e).');
    }
  }

  @override
  void markFailed(Draft draft) {
    try {
      write(failedKey, jsonEncode(_toJson(Draft(startedAt: draft.startedAt, appendTo: draft.appendTo))));
    } catch (_) {
      // Nothing more can be stored; the live notice is all that's left.
    }
  }

  @override
  void clear() {
    for (final key in [framesKey, failedKey]) {
      try {
        remove(key);
      } catch (_) {}
    }
  }

  static Map<String, Object?> _toJson(Draft d) => {
        'startedAt': d.startedAt.toIso8601String(),
        'appendTo': d.appendTo,
        // One flat list per frame, rounded, to keep a long take small.
        'frames': [
          for (final f in d.frames)
            [
              _round(f.t, 1000),
              f.midi == null ? null : _round(f.midi!, 100),
              _round(f.rms, 10000),
              _round(f.clarity, 1000),
            ],
        ],
      };

  static double _round(double v, int scale) => (v * scale).round() / scale;

  /// Null for a missing or unreadable draft: there is nothing to recover.
  static Draft? _decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final j = (jsonDecode(raw) as Map).cast<String, Object?>();
      return Draft(
        startedAt: DateTime.parse(j['startedAt']! as String),
        appendTo: j['appendTo'] as String?,
        frames: [
          for (final f in j['frames']! as List)
            PitchFrame(
              t: ((f as List)[0] as num).toDouble(),
              midi: (f[1] as num?)?.toDouble(),
              rms: (f[2] as num).toDouble(),
              clarity: (f[3] as num).toDouble(),
            ),
        ],
      );
    } catch (_) {
      return null;
    }
  }
}

/// A [KeyValueDraftStore] held in memory. Used in tests and on non-web
/// platforms. [capacity] limits how long one saved value may be, like a
/// nearly full browser store; [failWrites] refuses everything.
class MemoryDraftStore extends KeyValueDraftStore {
  MemoryDraftStore._(this._box)
      : super(
          read: (k) => _box.values[k],
          write: (k, v) {
            if (_box.failWrites || (_box.capacity != null && v.length > _box.capacity!)) {
              throw StateError('storage is full');
            }
            _box.values[k] = v;
          },
          remove: (k) => _box.values.remove(k),
        );

  factory MemoryDraftStore() => MemoryDraftStore._(_Box());

  final _Box _box;

  bool get isEmpty => _box.values.isEmpty;

  int? get capacity => _box.capacity;
  set capacity(int? v) => _box.capacity = v;

  bool get failWrites => _box.failWrites;
  set failWrites(bool v) => _box.failWrites = v;
}

class _Box {
  final Map<String, String> values = {};
  int? capacity;
  bool failWrites = false;
}

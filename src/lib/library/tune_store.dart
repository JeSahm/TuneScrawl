import 'dart:convert';

import 'tune.dart';
import 'tune_store_stub.dart' if (dart.library.js_interop) 'tune_store_web.dart' as platform;

/// Saving failed or the saved data couldn't be read.
class StoreException implements Exception {
  const StoreException(this.message);
  final String message;

  @override
  String toString() => 'StoreException: $message';
}

/// Where ideas are kept. Everything stays on this device.
abstract class TuneStore {
  /// All saved ideas, newest first. Throws [StoreException] if the saved
  /// data can't be read.
  Future<List<Tune>> load();

  /// Adds or replaces an idea. Throws [StoreException] if it can't be saved.
  Future<void> save(Tune tune);

  Future<void> delete(String id);

  /// The browser's local storage on web; memory elsewhere.
  factory TuneStore.device() => platform.createDeviceStore();
}

/// Keeps ideas as one JSON string, the same format the browser store writes,
/// so tests exercise the real saving and loading code.
class JsonTuneStore implements TuneStore {
  JsonTuneStore({required this.read, required this.write});

  final String? Function() read;
  final void Function(String) write;

  List<Tune> _decode() {
    final raw = read();
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return [for (final j in list) Tune.fromJson((j as Map).cast<String, Object?>())];
    } catch (e) {
      throw StoreException('Saved ideas couldn’t be read ($e).');
    }
  }

  void _encode(List<Tune> tunes) {
    try {
      write(jsonEncode([for (final t in tunes) t.toJson()]));
    } catch (e) {
      throw StoreException('The idea couldn’t be saved ($e).');
    }
  }

  @override
  Future<List<Tune>> load() async => _decode()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Future<void> save(Tune tune) async {
    final tunes = _decode()..removeWhere((t) => t.id == tune.id);
    _encode([...tunes, tune]);
  }

  @override
  Future<void> delete(String id) async => _encode(_decode()..removeWhere((t) => t.id == id));
}

/// A [JsonTuneStore] held in memory. Used in tests and on non-web platforms.
/// Set [failWrites] to simulate a full or blocked store.
class MemoryTuneStore extends JsonTuneStore {
  MemoryTuneStore._(this._box)
      : super(
          read: () => _box.value,
          write: (v) {
            if (_box.failWrites) throw StateError('storage is full');
            _box.value = v;
          },
        );

  factory MemoryTuneStore() => MemoryTuneStore._(_Box());

  final _Box _box;

  /// The raw saved string, exactly as the browser would hold it.
  String? get raw => _box.value;
  set raw(String? v) => _box.value = v;

  bool get failWrites => _box.failWrites;
  set failWrites(bool v) => _box.failWrites = v;
}

class _Box {
  String? value;
  bool failWrites = false;
}

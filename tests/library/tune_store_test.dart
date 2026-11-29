import 'package:flutter_test/flutter_test.dart';
import 'package:tunescrawl/library/tune.dart';
import 'package:tunescrawl/library/tune_store.dart';

import '../support/app_harness.dart';
import '../support/scores.dart';

void main() {
  test('a saved tune loads back with every note, name and date intact', () async {
    final store = MemoryTuneStore();
    final original = tuneOf(threeBars(), name: 'Chorus hook');
    await store.save(original);

    final loaded = (await store.load()).single;
    expect(loaded.id, original.id);
    expect(loaded.name, 'Chorus hook');
    expect(loaded.createdAt, fixedNow);
    expect(loaded.score.pitches, original.score.pitches);
    expect(loaded.score.durations, original.score.durations);
    expect(loaded.score.events[6].tie, isTrue);
    expect(loaded.score.bpm, original.score.bpm);
  });

  test('it is saved as plain JSON text, as the browser keeps it', () async {
    final store = MemoryTuneStore();
    await store.save(tuneOf(threeBars()));
    expect(store.raw, startsWith('[{"id":"t1","name":"Test tune"'));
  });

  test('saving the same tune again replaces it instead of duplicating it', () async {
    final store = MemoryTuneStore();
    final t = tuneOf(threeBars());
    await store.save(t);
    await store.save(t.copyWith(name: 'Renamed'));
    final all = await store.load();
    expect(all.map((t) => t.name), ['Renamed']);
  });

  test('ideas load newest first', () async {
    final store = MemoryTuneStore();
    await store.save(Tune(id: 'old', name: 'Old', createdAt: DateTime(2026, 1, 1), score: threeBars()));
    await store.save(Tune(id: 'new', name: 'New', createdAt: DateTime(2026, 9, 1), score: threeBars()));
    expect((await store.load()).map((t) => t.id), ['new', 'old']);
  });

  test('delete removes only that tune', () async {
    final store = MemoryTuneStore();
    await store.save(tuneOf(threeBars(), id: 'a'));
    await store.save(tuneOf(threeBars(), id: 'b'));
    await store.delete('a');
    expect((await store.load()).map((t) => t.id), ['b']);
  });

  test('a full or blocked store reports that saving failed', () async {
    final store = MemoryTuneStore()..failWrites = true;
    expect(store.save(tuneOf(threeBars())), throwsA(isA<StoreException>()));
  });

  test('unreadable saved data is reported, not treated as empty', () async {
    final store = MemoryTuneStore()..raw = '{not json';
    expect(store.load(), throwsA(isA<StoreException>()));
  });

  test('default names read like the prototype’s', () {
    expect(Tune.defaultName(DateTime(2026, 10, 26, 15, 12)), 'Idea from Oct 26, 3:12 PM');
    expect(Tune.defaultName(DateTime(2026, 1, 3, 0, 5)), 'Idea from Jan 3, 12:05 AM');
  });
}

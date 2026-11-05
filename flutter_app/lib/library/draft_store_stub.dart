import 'draft_store.dart';

/// Outside a browser there is no local storage yet, so a draft lasts until
/// the app closes.
DraftStore createDeviceDraftStore() => MemoryDraftStore();

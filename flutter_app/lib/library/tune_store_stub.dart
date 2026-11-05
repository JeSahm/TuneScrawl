import 'tune_store.dart';

/// Outside a browser there is no local storage yet, so ideas last until the
/// app closes.
TuneStore createDeviceStore() => MemoryTuneStore();

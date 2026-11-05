import 'package:web/web.dart' as web;

import 'tune_store.dart';

/// Ideas live in this browser's local storage, on this device only.
TuneStore createDeviceStore() => JsonTuneStore(
      read: () => web.window.localStorage.getItem(_key),
      write: (v) => web.window.localStorage.setItem(_key, v),
    );

const _key = 'tunescrawl.tunes';

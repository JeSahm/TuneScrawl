import 'package:web/web.dart' as web;

import 'draft_store.dart';

/// The draft lives in this browser's local storage, on this device only.
DraftStore createDeviceDraftStore() => KeyValueDraftStore(
      read: (k) => web.window.localStorage.getItem(k),
      write: (k, v) => web.window.localStorage.setItem(k, v),
      remove: (k) => web.window.localStorage.removeItem(k),
    );

import 'dart:typed_data';

import 'file_saver_stub.dart' if (dart.library.js_interop) 'file_saver_web.dart' as platform;

/// Hands a file to the person to keep, e.g. a browser download.
abstract class FileSaver {
  void save(String name, String content, {required String mimeType});

  void saveBytes(String name, Uint8List bytes, {required String mimeType});

  factory FileSaver.device() => platform.createDeviceSaver();
}

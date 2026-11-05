import 'dart:typed_data';

import 'file_saver.dart';

/// Outside a browser there is nowhere to download to yet.
FileSaver createDeviceSaver() => _NoSaver();

class _NoSaver implements FileSaver {
  @override
  void save(String name, String content, {required String mimeType}) =>
      throw UnsupportedError('Saving files needs a browser.');

  @override
  void saveBytes(String name, Uint8List bytes, {required String mimeType}) =>
      throw UnsupportedError('Saving files needs a browser.');
}

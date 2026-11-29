import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'file_saver.dart';

FileSaver createDeviceSaver() => _BrowserDownload();

/// A download made in the page itself, so the file never leaves the device
/// except where the person puts it.
class _BrowserDownload implements FileSaver {
  @override
  void save(String name, String content, {required String mimeType}) =>
      _download(name, web.Blob([content.toJS].toJS, web.BlobPropertyBag(type: mimeType)));

  @override
  void saveBytes(String name, Uint8List bytes, {required String mimeType}) =>
      _download(name, web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType)));

  void _download(String name, web.Blob blob) {
    final url = web.URL.createObjectURL(blob);
    final a = web.HTMLAnchorElement()
      ..href = url
      ..download = name;
    web.document.body!.append(a);
    a.click();
    a.remove();
    web.URL.revokeObjectURL(url);
  }
}

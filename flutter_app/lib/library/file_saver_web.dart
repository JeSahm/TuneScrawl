import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'file_saver.dart';

FileSaver createDeviceSaver() => _BrowserDownload();

/// A download made in the page itself, so the file never leaves the device
/// except where the person puts it.
class _BrowserDownload implements FileSaver {
  @override
  void save(String name, String content, {required String mimeType}) {
    final blob = web.Blob([content.toJS].toJS, web.BlobPropertyBag(type: mimeType));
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

import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Saves a text file in the browser's Downloads (step 6.11).
void downloadTextFile(String fileName, String text, {String type = 'application/json'}) {
  final blob = web.Blob([text.toJS].toJS, web.BlobPropertyBag(type: type));
  final url = web.URL.createObjectURL(blob);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName;
  web.document.body?.append(link);
  link.click();
  link.remove();
  web.URL.revokeObjectURL(url);
}

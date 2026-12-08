import 'dart:convert';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Browser download. Does not open the share sheet.
Future<String> saveInvoiceFile(Uint8List bytes, String filename) async {
  final anchor = web.HTMLAnchorElement()
    ..href = 'data:application/pdf;base64,${base64Encode(bytes)}'
    ..download = filename
    ..style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  return filename;
}

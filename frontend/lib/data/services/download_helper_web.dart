import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

/// Tipo MIME de las planillas Excel (.xlsx).
const xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Descarga [bytes] como archivo con el nombre y tipo indicados.
void triggerFileDownload(String filename, Uint8List bytes, {String mime = xlsxMime}) {
  final blob = web.Blob(<JSAny>[bytes.toJS].toJS, web.BlobPropertyBag(type: mime));
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = url;
  anchor.download = filename;
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
}

import 'dart:typed_data';

/// Tipo MIME de las planillas Excel (.xlsx).
const xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

void triggerFileDownload(String filename, Uint8List bytes, {String mime = xlsxMime}) {
  // No-op on non-web VM platforms.
}

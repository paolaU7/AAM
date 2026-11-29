import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Archivo elegido por el usuario.
class PickedFile {
  const PickedFile(this.name, this.mimeType, this.bytes);
  final String name;
  final String mimeType;
  final Uint8List bytes;
}

/// Abre el selector de archivos del navegador (en el celular ofrece cámara o galería).
/// Devuelve null si el usuario cancela.
Future<PickedFile?> pickFile({String accept = 'image/*,application/pdf'}) {
  final completer = Completer<PickedFile?>();
  final input = web.document.createElement('input') as web.HTMLInputElement
    ..type = 'file'
    ..accept = accept;

  void done(PickedFile? f) {
    if (!completer.isCompleted) completer.complete(f);
  }

  input.onchange = ((web.Event _) {
    final files = input.files;
    if (files == null || files.length == 0) {
      done(null);
      return;
    }
    final file = files.item(0)!;
    final reader = web.FileReader();
    reader.onload = ((web.Event _) {
      final buffer = reader.result as JSArrayBuffer;
      done(PickedFile(file.name, file.type, buffer.toDart.asUint8List()));
    }).toJS;
    reader.onerror = ((web.Event _) => done(null)).toJS;
    reader.readAsArrayBuffer(file);
  }).toJS;
  input.setProperty('oncancel'.toJS, ((web.Event _) => done(null)).toJS);
  input.click();
  return completer.future;
}

/// Abre un archivo (por ejemplo, la foto o el PDF de un certificado) en una pestaña nueva.
void openBytes(String filename, String mimeType, Uint8List bytes) {
  final blob = web.Blob(<JSAny>[bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType));
  final url = web.URL.createObjectURL(blob);
  final opened = web.window.open(url, '_blank');
  if (opened == null) {
    // Si el navegador bloquea la pestaña, se descarga.
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..download = filename;
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
  }
  Timer(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
}

/// Web NFC (Chrome para Android, con HTTPS o localhost).
bool get webNfcSupported => globalContext.has('NDEFReader');

/// Espera a que se apoye una pulsera en el celular y devuelve su número de serie (UID),
/// por ejemplo "04:a1:b2:c3:d4:e5:f6".
Future<String> scanNfcSerial({Duration timeout = const Duration(seconds: 30)}) async {
  if (!webNfcSupported) {
    throw UnsupportedError('Este dispositivo no puede leer NFC desde el navegador.');
  }
  final ctor = globalContext.getProperty<JSFunction>('NDEFReader'.toJS);
  final reader = ctor.callAsConstructor<JSObject>();
  final abort = web.AbortController();
  final completer = Completer<String>();

  reader.setProperty(
    'onreading'.toJS,
    ((JSObject event) {
      final serial = event.getProperty<JSString?>('serialNumber'.toJS)?.toDart ?? '';
      if (!completer.isCompleted) {
        serial.isEmpty
            ? completer.completeError(StateError('La pulsera no informó su número de serie.'))
            : completer.complete(serial);
      }
    }).toJS,
  );
  reader.setProperty(
    'onreadingerror'.toJS,
    ((JSObject _) {
      if (!completer.isCompleted) completer.completeError(StateError('No se pudo leer la pulsera. Probá de nuevo.'));
    }).toJS,
  );

  final options = JSObject()..setProperty('signal'.toJS, abort.signal);
  try {
    await reader.callMethod<JSPromise<JSAny?>>('scan'.toJS, options).toDart;
    return await completer.future.timeout(timeout);
  } on TimeoutException {
    throw StateError('No se detectó ninguna pulsera. Acercala a la parte trasera del celular.');
  } finally {
    abort.abort();
  }
}

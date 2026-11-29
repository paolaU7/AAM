import 'dart:typed_data';

/// Archivo elegido por el usuario.
class PickedFile {
  const PickedFile(this.name, this.mimeType, this.bytes);
  final String name;
  final String mimeType;
  final Uint8List bytes;
}

/// Fuera del navegador no hay selector de archivos.
Future<PickedFile?> pickFile({String accept = 'image/*,application/pdf'}) async => null;

/// Fuera del navegador no se puede abrir el archivo.
void openBytes(String filename, String mimeType, Uint8List bytes) {}

/// Web NFC solo existe en Chrome para Android.
bool get webNfcSupported => false;

Future<String> scanNfcSerial({Duration timeout = const Duration(seconds: 30)}) =>
    Future.error(UnsupportedError('Este dispositivo no puede leer NFC desde el navegador.'));

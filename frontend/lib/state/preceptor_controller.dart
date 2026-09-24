import 'package:flutter/foundation.dart';

import '../data/models/preceptor_models.dart';
import '../data/services/aam_api_client.dart';

/// Estado del panel de preceptores: sus cursos asignados y la asistencia de hoy.
class PreceptorController extends ChangeNotifier {
  PreceptorController(this.api);

  final AamApiClient api;

  List<PreceptorCourse> courses = [];
  String today = '';
  bool loading = false;
  String? error;
  bool _loadedOnce = false;

  /// Perfil propio y foto (Configuración).
  MyProfile? profile;
  Uint8List? avatar;

  /// Modo vinculación de pulseras/tarjetas activado desde Configuración.
  bool linkingMode = false;

  bool get loadedOnce => _loadedOnce;

  void setLinkingMode(bool on) {
    linkingMode = on;
    notifyListeners();
  }

  Future<void> loadProfile() async {
    try {
      profile = await api.getMyProfile();
      avatar = profile!.hasAvatar ? await api.getMyAvatar() : null;
      notifyListeners();
    } catch (_) {
      // El panel funciona igual sin el perfil (se reintenta al abrir Configuración).
    }
  }

  Future<void> updateName(String name) async {
    profile = await api.updateMyName(name);
    notifyListeners();
  }

  Future<void> updateAvatar(Uint8List bytes, String contentType) async {
    profile = await api.setMyAvatar(bytes, contentType);
    avatar = bytes;
    notifyListeners();
  }

  Future<void> load() async {
    loading = true;
    notifyListeners();
    try {
      final (date, list) = await api.precCourses();
      today = date;
      courses = list;
      error = null;
    } catch (e) {
      error = e.toString();
    } finally {
      loading = false;
      _loadedOnce = true;
      notifyListeners();
    }
  }
}

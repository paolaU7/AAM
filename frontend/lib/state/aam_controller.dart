import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/aam_models.dart';
import '../data/models/preceptor_models.dart';
import '../data/services/aam_api_client.dart';
import '../data/services/sse_client.dart';

enum AamNavSection { controlCenter, totems, attendance, studentsCourses, accounts, settings }

class AamController extends ChangeNotifier {
  AamController({AamApiClient? api}) : api = api ?? AamApiClient();

  static const _tokenKey = 'aam_jwt_token';
  /// Preferencia de tema por usuario (cada cuenta guarda la suya en el navegador).
  static String _lightModeKey(String userId) => 'aam_light_mode_$userId';

  final AamApiClient api;

  AuthUser? currentUser;
  bool restoringSession = true;
  bool loadingData = false;
  bool sseConnected = false;
  String? errorMessage;

  AamNavSection activeSection = AamNavSection.controlCenter;

  /// Búsqueda de la sección actual (barra superior). Se limpia al cambiar de sección.
  String searchQuery = '';

  /// Apartado activo de "Alumnos y cursos": 0 = Alumnos, 1 = Cursos.
  int studentsCoursesTab = 0;

  /// Modo claro del usuario en sesión (Dirección o preceptor). El login es siempre oscuro.
  bool lightMode = false;

  /// Pestaña activa del panel de preceptores (se conserva al cambiar de tema).
  int preceptorTab = 0;

  DashboardSummary? summary;
  SchoolSettings? settings;
  List<Totem> totems = [];
  List<Course> courses = [];
  List<Student> students = [];
  List<AttendanceItem> attendance = [];
  List<Account> accounts = [];

  /// Divisiones configuradas por año (1..7). Mínimo 3.
  Map<int, int> divisionsByYear = {for (var y = 1; y <= 7; y++) y: 3};

  /// Fotos de perfil de las cuentas (id -> imagen; null = sin foto). Se cargan bajo demanda.
  final Map<String, Uint8List?> accountAvatars = {};
  final Set<String> _avatarRequests = {};

  /// Avisos de preceptores a Dirección (bandeja del panel de administración).
  List<Notice> notices = [];
  int get unreadNotices => notices.where((n) => !n.isRead).length;

  /// Avisos que esperan revisión de Dirección (los de la campana).
  List<Notice> get pendingNotices => notices.where((n) => n.isPending).toList();

  /// Avisos marcados "A tener en cuenta" (se muestran en Inicio).
  List<Notice> get notedNotices => notices.where((n) => n.isNoted).toList();

  /// Avisos que siguen en las notificaciones: pendientes y "A tener en cuenta".
  /// Los resueltos e ignorados salen de las notificaciones (quedan guardados en la base).
  List<Notice> get activeNotices => notices.where((n) => n.isPending || n.isNoted).toList();

  final Map<String, LiveScanState> scanStates = {};
  final List<PairingHistoryEntry> pairingHistory = [];

  AamSseSubscription? _sseSub;
  Timer? _countdownTimer;
  Timer? _heartbeatPollTimer;

  bool get isAuthenticated => currentUser != null;

  /// Cuentas de dirección: pueden gestionar cuentas de usuario.
  bool get isAdmin => currentUser?.role == 'admin';

  LiveScanState scanStateFor(String totemId) => scanStates.putIfAbsent(totemId, () => LiveScanState());

  Future<void> init() async {
    restoringSession = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_tokenKey);
      if (saved != null && saved.isNotEmpty) {
        api.token = saved;
        currentUser = await api.me();
        lightMode = prefs.getBool(_lightModeKey(currentUser!.id)) ?? false;
        await refreshAll();
        _startRealtime();
      }
    } catch (_) {
      api.token = null;
      currentUser = null;
    } finally {
      restoringSession = false;
      notifyListeners();
    }
  }

  Future<void> login(String email, String password) async {
    errorMessage = null;
    final (token, user) = await api.login(email, password);
    currentUser = user;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    lightMode = prefs.getBool(_lightModeKey(user.id)) ?? false;
    preceptorTab = 0;
    await refreshAll();
    _startRealtime();
    notifyListeners();
  }

  Future<void> logout() async {
    _stopRealtime();
    api.token = null;
    currentUser = null;
    summary = null;
    totems = [];
    courses = [];
    students = [];
    attendance = [];
    accounts = [];
    notices = [];
    lightMode = false;
    preceptorTab = 0;
    accountAvatars.clear();
    _avatarRequests.clear();
    searchQuery = '';
    studentsCoursesTab = 0;
    workshopGroups.clear();
    activeSection = AamNavSection.controlCenter;
    scanStates.clear();
    pairingHistory.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    notifyListeners();
  }

  void setSection(AamNavSection section) {
    if (activeSection == section) return;
    activeSection = section;
    searchQuery = '';
    notifyListeners();
  }

  /// Refleja un cambio de nombre hecho desde el perfil propio.
  void updateCurrentUserName(String fullName) {
    final u = currentUser;
    if (u == null) return;
    currentUser = AuthUser(id: u.id, email: u.email, fullName: fullName, role: u.role);
    notifyListeners();
  }

  void setSearchQuery(String q) {
    if (searchQuery == q) return;
    searchQuery = q;
    notifyListeners();
  }

  void setStudentsCoursesTab(int tab) {
    if (studentsCoursesTab == tab) return;
    studentsCoursesTab = tab;
    searchQuery = '';
    notifyListeners();
  }

  /// Alterna modo claro/oscuro y guarda la preferencia del usuario en sesión.
  Future<void> setLightMode(bool light) async {
    lightMode = light;
    notifyListeners();
    final id = currentUser?.id;
    if (id == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_lightModeKey(id), light);
  }

  void setPreceptorTab(int tab) {
    if (preceptorTab == tab) return;
    preceptorTab = tab;
    notifyListeners();
  }

  Future<void> refreshAll() async {
    // Los datos del panel de administración son solo para dirección; los preceptores
    // usan su propio panel (PreceptorController).
    if (!isAuthenticated || !isAdmin) return;
    loadingData = true;
    notifyListeners();
    try {
      final results = await Future.wait([
        api.getDashboardSummary(),
        api.listTotems(),
        api.listCourses(),
        api.listStudents(),
        api.listAttendance(),
        api.getSettings(),
      ]);
      summary = results[0] as DashboardSummary;
      totems = results[1] as List<Totem>;
      courses = results[2] as List<Course>;
      students = results[3] as List<Student>;
      attendance = results[4] as List<AttendanceItem>;
      settings = results[5] as SchoolSettings;
      accounts = isAdmin ? await api.listAccounts() : [];
      divisionsByYear = {for (final y in await api.getCourseStructure()) y.year: y.divisions};
      _syncAvatarCache();
      await loadNotices();
      errorMessage = null;
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      loadingData = false;
      notifyListeners();
    }
  }

  Future<void> refreshAttendanceOnly({
    String? date,
    String? courseId,
    String? totemId,
    String? status,
    String? source,
    String? query,
  }) async {
    attendance = await api.listAttendance(
      date: date,
      courseId: courseId,
      totemId: totemId,
      status: status,
      source: source,
      query: query,
    );
    notifyListeners();
  }

  void _startRealtime() {
    _stopRealtime();
    if (!isAdmin) return;
    final tok = api.token;
    if (tok != null && tok.isNotEmpty) {
      final url = '${api.baseUrl}/api/events/stream?token=${Uri.encodeComponent(tok)}';
      _sseSub = connectAamSse(
        url: url,
        onStatus: (connected) {
          if (sseConnected != connected) {
            sseConnected = connected;
            notifyListeners();
          }
        },
        onEvent: _handleSseEvent,
      );
    }

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      var changed = false;
      for (final t in totems) {
        if (t.isPairing && t.timeoutSeconds > 0) {
          t.timeoutSeconds--;
          changed = true;
          if (t.timeoutSeconds == 0) {
            t.mode = 'attendance';
          }
        }
      }
      if (changed) notifyListeners();
    });

    _heartbeatPollTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
      if (!isAuthenticated) return;
      try {
        totems = await api.listTotems();
        notifyListeners();
      } catch (_) {}
    });
  }

  void _stopRealtime() {
    _sseSub?.close();
    _sseSub = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _heartbeatPollTimer?.cancel();
    _heartbeatPollTimer = null;
    sseConnected = false;
  }

  void _handleSseEvent(String eventName, String rawData) {
    try {
      final data = jsonDecode(rawData) as Map<String, dynamic>;
      switch (eventName) {
        case 'card_scanned':
          final deviceId = (data['device_id'] ?? '').toString();
          final cardUid = (data['card_uid'] ?? '').toString();
          final prevJson = data['previous_owner'];
          final state = scanStateFor(deviceId);
          state.scannedUid = cardUid;
          state.scannedAt = DateTime.now();
          state.previousOwner = prevJson is Map<String, dynamic> ? PreviousOwnerInfo.fromJson(prevJson) : null;
          notifyListeners();
        case 'device_mode_changed':
          final deviceId = (data['device_id'] ?? '').toString();
          final mode = (data['mode'] ?? 'attendance').toString();
          final timeout = (data['timeout_seconds'] as num?)?.toInt() ?? 0;
          for (final t in totems) {
            if (t.id == deviceId) {
              t.mode = mode;
              t.timeoutSeconds = timeout;
            }
          }
          notifyListeners();
        case 'pairing_success':
          final entry = PairingHistoryEntry(
            totemId: (data['device_id'] ?? '').toString(),
            studentName: (data['student_name'] ?? '').toString(),
            courseName: (data['course_name'] ?? '').toString(),
            cardUid: (data['card_uid'] ?? '').toString(),
            pairedAt: DateTime.now(),
          );
          pairingHistory.insert(0, entry);
          if (pairingHistory.length > 25) {
            pairingHistory.removeLast();
          }
          unawaited(refreshAll());
        case 'device_heartbeat':
          final deviceId = (data['device_id'] ?? '').toString();
          final online = data['online'] as bool? ?? true;
          final mode = data['mode']?.toString();
          final lastSeen = DateTime.tryParse((data['last_seen_at'] ?? '').toString());
          for (final t in totems) {
            if (t.id == deviceId) {
              t.online = online;
              if (mode != null) t.mode = mode;
              if (lastSeen != null) t.lastSeenAt = lastSeen;
            }
          }
          notifyListeners();
        case 'notice_created':
          // Un preceptor envió un aviso: se actualiza la bandeja (la campana lo muestra).
          unawaited(loadNotices());
        case 'attendance_recorded':
          unawaited(refreshAll());
      }
    } catch (_) {}
  }

  Future<void> toggleTotemMode(Totem totem, {String? courseId}) async {
    final nextMode = totem.isPairing ? 'attendance' : 'pairing';
    final res = await api.setTotemMode(totem.id, nextMode, courseId: courseId);
    totem.mode = (res['mode'] ?? nextMode).toString();
    totem.timeoutSeconds = (res['timeout_seconds'] as num?)?.toInt() ?? 0;
    notifyListeners();
  }

  Future<void> pairStudentCard({
    required String studentId,
    required String cardUid,
    required String totemId,
    bool forceReassign = false,
  }) async {
    await api.assignCard(studentId: studentId, nfcUid: cardUid, forceReassign: forceReassign, deviceId: totemId);
    final state = scanStateFor(totemId);
    state.scannedUid = '';
    state.previousOwner = null;
    await refreshAll();
  }

  Future<void> unlinkStudentCard(String studentId) async {
    await api.unlinkCard(studentId);
    await refreshAll();
  }

  Future<CreatedTotemResponse> createTotem(String name, String location) async {
    final res = await api.createTotem(name: name, location: location);
    await refreshAll();
    return res;
  }

  Future<void> updateTotem(String id, String name, String location) async {
    await api.updateTotem(id, name: name, location: location);
    await refreshAll();
  }

  Future<void> toggleRevokeTotem(Totem t) async {
    if (t.isRevoked) {
      await api.restoreTotem(t.id);
    } else {
      await api.revokeTotem(t.id);
    }
    await refreshAll();
  }

  Future<CreatedTotemResponse> rotateTotemKey(String id) async {
    final res = await api.rotateTotemKey(id);
    await refreshAll();
    return res;
  }

  Future<Map<String, dynamic>> simulateScan(String totemId, {String? tagUid, String? dni}) async {
    final res = await api.simulateScan(totemId, tagUid: tagUid, dni: dni);
    if (res['status'] == 'pairing_scanned') {
      final state = scanStateFor(totemId);
      state.scannedUid = (res['card_uid'] ?? '').toString();
      state.scannedAt = DateTime.now();
      final prev = res['previous_owner'];
      state.previousOwner = prev is Map<String, dynamic> ? PreviousOwnerInfo.fromJson(prev) : null;
      notifyListeners();
    } else {
      await refreshAll();
    }
    return res;
  }

  Future<void> createStudent({
    required String firstName,
    required String lastName,
    required String dni,
    required String courseId,
  }) async {
    await api.createStudent(firstName: firstName, lastName: lastName, dni: dni, courseId: courseId);
    await refreshAll();
  }

  Future<void> deleteStudent(String id) async {
    await api.deleteStudent(id);
    await refreshAll();
  }

  Future<void> createCourse({required int yearLevel, required int division}) async {
    await api.createCourse(yearLevel: yearLevel, division: division);
    await refreshAll();
  }

  Future<void> deleteCourse(String id) async {
    await api.deleteCourse(id);
    await refreshAll();
  }

  // ---------- Grupos de taller ----------

  /// Grupos de taller por curso (se cargan bajo demanda).
  final Map<String, List<WorkshopGroup>> workshopGroups = {};

  Future<List<WorkshopGroup>> loadWorkshopGroups(String courseId) async {
    final groups = await api.listWorkshopGroups(courseId);
    workshopGroups[courseId] = groups;
    notifyListeners();
    return groups;
  }

  Future<void> createWorkshopGroup(String courseId) async {
    await api.createWorkshopGroup(courseId);
    await Future.wait([loadWorkshopGroups(courseId), refreshAll()]);
  }

  Future<void> deleteWorkshopGroup(String courseId, String groupId) async {
    await api.deleteWorkshopGroup(groupId);
    await Future.wait([loadWorkshopGroups(courseId), refreshAll()]);
  }

  Future<void> setStudentWorkshopGroup(Student student, String? groupId) async {
    final updated = await api.setStudentWorkshopGroup(student.id, groupId);
    students = [for (final s in students) s.id == updated.id ? updated : s];
    await loadWorkshopGroups(student.courseId);
  }

  // ---------- Fotos de perfil ----------

  /// Marca para volver a pedir las fotos de cuentas que cambiaron (o ya no tienen).
  void _syncAvatarCache() {
    for (final a in accounts) {
      if (!a.hasAvatar) {
        accountAvatars[a.id] = null;
        _avatarRequests.add(a.id);
      } else if (accountAvatars[a.id] == null) {
        accountAvatars.remove(a.id);
        _avatarRequests.remove(a.id);
      }
    }
  }

  /// Foto de una cuenta; la primera vez la descarga y avisa cuando llega.
  Uint8List? avatarFor(String accountId) {
    if (!_avatarRequests.contains(accountId)) {
      _avatarRequests.add(accountId);
      final hasPhoto = accounts.any((a) => a.id == accountId && a.hasAvatar);
      if (hasPhoto) {
        api
            .getAccountAvatar(accountId)
            .then((bytes) {
              accountAvatars[accountId] = bytes;
              notifyListeners();
            })
            .catchError((_) {});
      }
    }
    return accountAvatars[accountId];
  }

  /// Dirección cambia su propia foto (se ve en el menú de perfil y en Cuentas).
  Future<void> updateMyAvatar(Uint8List bytes, String contentType) async {
    await api.setMyAvatar(bytes, contentType);
    final me = currentUser?.id;
    if (me != null) {
      accountAvatars[me] = bytes;
      _avatarRequests.add(me);
      accounts = [
        for (final a in accounts)
          a.id == me
              ? Account(
                  id: a.id,
                  username: a.username,
                  fullName: a.fullName,
                  role: a.role,
                  isActive: a.isActive,
                  courseIds: a.courseIds,
                  hasAvatar: true,
                )
              : a,
      ];
    }
    notifyListeners();
  }

  // ---------- Estructura de cursos ----------

  Future<void> setYearDivisions(int year, int divisions) async {
    await api.setYearDivisions(year, divisions);
    divisionsByYear = {...divisionsByYear, year: divisions};
    notifyListeners();
  }

  // ---------- Avisos de preceptores ----------

  Future<void> loadNotices() async {
    if (!isAdmin) return;
    try {
      notices = await api.listNotices();
      notifyListeners();
    } catch (_) {
      // Si el almacenamiento no soporta avisos, la bandeja queda vacía.
    }
  }

  /// Marca un aviso como leído (al abrirlo).
  Future<void> markNoticeRead(Notice n) async {
    if (n.isRead) return;
    final updated = await api.readNotice(n.id);
    notices = [for (final x in notices) x.id == updated.id ? updated : x];
    notifyListeners();
  }

  /// Cambia el estado de un aviso; actualiza el mismo aviso en la lista (no lo duplica).
  Future<void> setNoticeStatus(Notice n, String status) async {
    final updated = await api.setNoticeStatus(n.id, status);
    notices = [for (final x in notices) x.id == updated.id ? updated : x];
    notifyListeners();
  }

  // ---------- Cuentas ----------

  Future<void> createAccount({
    required String username,
    required String fullName,
    required String password,
    required String role,
  }) async {
    await api.createAccount(username: username, fullName: fullName, password: password, role: role);
    accounts = await api.listAccounts();
    notifyListeners();
  }

  Future<void> updateAccount(Account account, {String? username, String? fullName, bool? isActive, String? password}) async {
    await api.updateAccount(
      account.id,
      username: username ?? account.username,
      fullName: fullName ?? account.fullName,
      isActive: isActive ?? account.isActive,
      password: password,
    );
    accounts = await api.listAccounts();
    notifyListeners();
  }

  Future<void> deleteAccount(String id) async {
    await api.deleteAccount(id);
    accounts = await api.listAccounts();
    notifyListeners();
  }

  Future<void> setPreceptorCourses(String id, List<String> courseIds) async {
    await api.setPreceptorCourses(id, courseIds);
    accounts = await api.listAccounts();
    notifyListeners();
  }

  Future<void> saveSettings(SchoolSettings next) async {
    settings = await api.updateSettings(next);
    notifyListeners();
  }

  @override
  void dispose() {
    _stopRealtime();
    super.dispose();
  }
}

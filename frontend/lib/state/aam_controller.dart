import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/aam_models.dart';
import '../data/services/aam_api_client.dart';
import '../data/services/sse_client.dart';

enum AamNavSection {
  controlCenter,
  pairingWorkbench,
  totems,
  attendance,
  directorySettings,
}

class AamController extends ChangeNotifier {
  AamController({AamApiClient? api}) : api = api ?? AamApiClient();

  static const _tokenKey = 'aam_jwt_token';

  final AamApiClient api;

  AuthUser? currentUser;
  bool restoringSession = true;
  bool loadingData = false;
  bool sseConnected = false;
  String? errorMessage;

  AamNavSection activeSection = AamNavSection.controlCenter;

  DashboardSummary? summary;
  SchoolSettings? settings;
  List<Totem> totems = [];
  List<Course> courses = [];
  List<Student> students = [];
  List<AttendanceItem> attendance = [];

  final Map<String, LiveScanState> scanStates = {};
  final List<PairingHistoryEntry> pairingHistory = [];

  AamSseSubscription? _sseSub;
  Timer? _countdownTimer;
  Timer? _heartbeatPollTimer;

  bool get isAuthenticated => currentUser != null;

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
    scanStates.clear();
    pairingHistory.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    notifyListeners();
  }

  void setSection(AamNavSection section) {
    if (activeSection == section) return;
    activeSection = section;
    notifyListeners();
  }

  Future<void> refreshAll() async {
    if (!isAuthenticated) return;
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
    await api.assignCard(
      studentId: studentId,
      nfcUid: cardUid,
      forceReassign: forceReassign,
      deviceId: totemId,
    );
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

  Future<void> createCourse({
    required String name,
    required String shift,
    required int yearLevel,
    required String division,
    required String startTime,
    required int lateToleranceMinutes,
  }) async {
    await api.createCourse(
      name: name,
      shift: shift,
      yearLevel: yearLevel,
      division: division,
      startTime: startTime,
      lateToleranceMinutes: lateToleranceMinutes,
    );
    await refreshAll();
  }

  Future<void> deleteCourse(String id) async {
    await api.deleteCourse(id);
    await refreshAll();
  }

  Future<void> recordManualAttendance({
    required String studentId,
    required String status,
    String? note,
  }) async {
    await api.recordManualAttendance(studentId: studentId, status: status, note: note);
    await refreshAll();
  }

  Future<void> updateAttendanceStatus(String id, String status, {String? note}) async {
    await api.updateAttendanceStatus(id, status, note: note);
    await refreshAll();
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

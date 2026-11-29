import 'dart:convert';
import 'package:http/http.dart' as http;
import 'dart:typed_data';
import '../models/aam_models.dart';
import '../models/preceptor_models.dart';

class AamApiException implements Exception {
  AamApiException(this.statusCode, this.message);
  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

class AamApiClient {
  AamApiClient({String? baseUrl, http.Client? client})
    : baseUrl = _normalizeBase(baseUrl ?? const String.fromEnvironment('AAM_API_URL', defaultValue: 'http://localhost:8000')),
      _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;
  String? token;

  static String _normalizeBase(String raw) {
    var v = raw.trim();
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    return v;
  }

  Map<String, String> _headers({bool jsonBody = true}) => {
    if (jsonBody) 'Content-Type': 'application/json',
    if (token != null && token!.isNotEmpty) 'Authorization': 'Bearer $token',
  };

  dynamic _decode(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (res.body.isEmpty) return null;
      return jsonDecode(utf8.decode(res.bodyBytes));
    }
    String msg = 'Error HTTP ${res.statusCode}';
    try {
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (body is Map<String, dynamic> && body['detail'] != null) {
        msg = body['detail'].toString();
      }
    } catch (_) {}
    throw AamApiException(res.statusCode, msg);
  }

  Future<(String, AuthUser)> login(String email, String password) async {
    final res = await _client.post(
      Uri.parse('$baseUrl/api/auth/login'),
      headers: _headers(),
      body: jsonEncode({'email': email, 'password': password}),
    );
    final data = _decode(res) as Map<String, dynamic>;
    final tok = (data['access_token'] ?? '').toString();
    final user = AuthUser.fromJson(data['user'] as Map<String, dynamic>);
    token = tok;
    return (tok, user);
  }

  Future<AuthUser> me() async {
    final res = await _client.get(Uri.parse('$baseUrl/api/auth/me'), headers: _headers(jsonBody: false));
    return AuthUser.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<DashboardSummary> getDashboardSummary({String? date}) async {
    final uri = Uri.parse(
      '$baseUrl/api/dashboard/summary',
    ).replace(queryParameters: {if (date != null && date.isNotEmpty) 'date': date});
    final res = await _client.get(uri, headers: _headers(jsonBody: false));
    return DashboardSummary.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<SchoolSettings> getSettings() async {
    final res = await _client.get(Uri.parse('$baseUrl/api/settings'), headers: _headers(jsonBody: false));
    return SchoolSettings.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<SchoolSettings> updateSettings(SchoolSettings settings) async {
    final res = await _client.put(Uri.parse('$baseUrl/api/settings'), headers: _headers(), body: jsonEncode(settings.toJson()));
    return SchoolSettings.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<List<Course>> listCourses() async {
    final res = await _client.get(Uri.parse('$baseUrl/api/courses'), headers: _headers(jsonBody: false));
    final list = _decode(res) as List<dynamic>;
    return list.map((e) => Course.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Crea un curso a partir de año (1-7) y división (1-7). El nombre lo arma el backend: "1ro 1ra".
  Future<Course> createCourse({required int yearLevel, required int division}) async {
    final res = await _client.post(
      Uri.parse('$baseUrl/api/courses'),
      headers: _headers(),
      body: jsonEncode({'year_level': yearLevel, 'division': division}),
    );
    return Course.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<void> deleteCourse(String id) async {
    final res = await _client.delete(Uri.parse('$baseUrl/api/courses/$id'), headers: _headers(jsonBody: false));
    _decode(res);
  }

  Future<List<Student>> listStudents({String? courseId, String? query, bool unpairedOnly = false}) async {
    final uri = Uri.parse('$baseUrl/api/students').replace(
      queryParameters: {
        if (courseId != null && courseId.isNotEmpty) 'course_id': courseId,
        if (query != null && query.isNotEmpty) 'q': query,
        if (unpairedOnly) 'unpaired': 'true',
      },
    );
    final res = await _client.get(uri, headers: _headers(jsonBody: false));
    final list = _decode(res) as List<dynamic>;
    return list.map((e) => Student.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<Student> createStudent({
    required String firstName,
    required String lastName,
    required String dni,
    required String courseId,
  }) async {
    final res = await _client.post(
      Uri.parse('$baseUrl/api/students'),
      headers: _headers(),
      body: jsonEncode({'first_name': firstName, 'last_name': lastName, 'dni': dni, 'course_id': courseId}),
    );
    return Student.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<void> deleteStudent(String id) async {
    final res = await _client.delete(Uri.parse('$baseUrl/api/students/$id'), headers: _headers(jsonBody: false));
    _decode(res);
  }

  Future<Student> assignCard({
    required String studentId,
    required String nfcUid,
    required bool forceReassign,
    String? deviceId,
  }) async {
    final res = await _client.put(
      Uri.parse('$baseUrl/api/students/$studentId/card'),
      headers: _headers(),
      body: jsonEncode({'nfc_uid': nfcUid, 'force_reassign': forceReassign, 'device_id': ?deviceId}),
    );
    return Student.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<void> unlinkCard(String studentId) async {
    final res = await _client.delete(Uri.parse('$baseUrl/api/students/$studentId/card'), headers: _headers(jsonBody: false));
    _decode(res);
  }

  Future<List<Totem>> listTotems() async {
    final res = await _client.get(Uri.parse('$baseUrl/api/totems'), headers: _headers(jsonBody: false));
    final list = _decode(res) as List<dynamic>;
    return list.map((e) => Totem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<CreatedTotemResponse> createTotem({required String name, required String location}) async {
    final res = await _client.post(
      Uri.parse('$baseUrl/api/totems'),
      headers: _headers(),
      body: jsonEncode({'name': name, 'location': location}),
    );
    return CreatedTotemResponse.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<Totem> updateTotem(String id, {required String name, required String location}) async {
    final res = await _client.patch(
      Uri.parse('$baseUrl/api/totems/$id'),
      headers: _headers(),
      body: jsonEncode({'name': name, 'location': location}),
    );
    return Totem.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<Totem> revokeTotem(String id) async {
    final res = await _client.post(Uri.parse('$baseUrl/api/totems/$id/revoke'), headers: _headers(jsonBody: false));
    return Totem.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<Totem> restoreTotem(String id) async {
    final res = await _client.post(Uri.parse('$baseUrl/api/totems/$id/restore'), headers: _headers(jsonBody: false));
    return Totem.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<CreatedTotemResponse> rotateTotemKey(String id) async {
    final res = await _client.post(Uri.parse('$baseUrl/api/totems/$id/rotate-key'), headers: _headers(jsonBody: false));
    return CreatedTotemResponse.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> setTotemMode(String id, String mode, {String? courseId}) async {
    final res = await _client.post(
      Uri.parse('$baseUrl/api/totems/$id/mode'),
      headers: _headers(),
      body: jsonEncode({'mode': mode, 'course_id': ?courseId}),
    );
    return _decode(res) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> simulateScan(String totemId, {String? tagUid, String? dni}) async {
    final res = await _client.post(
      Uri.parse('$baseUrl/api/totems/$totemId/simulate-scan'),
      headers: _headers(),
      body: jsonEncode({
        if (tagUid != null && tagUid.isNotEmpty) 'tag_uid': tagUid,
        if (dni != null && dni.isNotEmpty) 'dni': dni,
      }),
    );
    return _decode(res) as Map<String, dynamic>;
  }

  Future<List<AttendanceItem>> listAttendance({
    String? date,
    String? courseId,
    String? totemId,
    String? status,
    String? source,
    String? query,
  }) async {
    final uri = Uri.parse('$baseUrl/api/attendance').replace(
      queryParameters: {
        if (date != null && date.isNotEmpty) 'date': date,
        if (courseId != null && courseId.isNotEmpty) 'course_id': courseId,
        if (totemId != null && totemId.isNotEmpty) 'totem_id': totemId,
        if (status != null && status.isNotEmpty) 'status': status,
        if (source != null && source.isNotEmpty) 'source': source,
        if (query != null && query.isNotEmpty) 'q': query,
      },
    );
    final res = await _client.get(uri, headers: _headers(jsonBody: false));
    final list = _decode(res) as List<dynamic>;
    return list.map((e) => AttendanceItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<AttendanceItem> recordManualAttendance({required String studentId, required String status, String? note}) async {
    final res = await _client.post(
      Uri.parse('$baseUrl/api/attendance/manual'),
      headers: _headers(),
      body: jsonEncode({'student_id': studentId, 'status': status, 'note': ?note}),
    );
    return AttendanceItem.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<AttendanceItem> updateAttendanceStatus(String id, String status, {String? note}) async {
    final res = await _client.patch(
      Uri.parse('$baseUrl/api/attendance/$id'),
      headers: _headers(),
      body: jsonEncode({'status': status, 'note': ?note}),
    );
    return AttendanceItem.fromJson(_decode(res) as Map<String, dynamic>);
  }

  /// Asistencia filtrada como planilla Excel (.xlsx).
  Future<Uint8List> downloadAttendanceXlsx({
    String? date,
    String? courseId,
    String? totemId,
    String? status,
    String? source,
    String? query,
  }) async {
    final uri = Uri.parse('$baseUrl/api/attendance/export.xlsx').replace(
      queryParameters: {
        if (date != null && date.isNotEmpty) 'date': date,
        if (courseId != null && courseId.isNotEmpty) 'course_id': courseId,
        if (totemId != null && totemId.isNotEmpty) 'totem_id': totemId,
        if (status != null && status.isNotEmpty) 'status': status,
        if (source != null && source.isNotEmpty) 'source': source,
        if (query != null && query.isNotEmpty) 'q': query,
      },
    );
    final res = await _client.get(uri, headers: _headers(jsonBody: false));
    if (res.statusCode != 200) {
      throw AamApiException(res.statusCode, 'No se pudo exportar la planilla de asistencia.');
    }
    return res.bodyBytes;
  }

  /// Plantilla "Curso con alumnos" para importar (.xlsx).
  Future<Uint8List> downloadImportTemplate() async {
    final res = await _client.get(Uri.parse('$baseUrl/api/students/import/template.xlsx'), headers: _headers(jsonBody: false));
    if (res.statusCode != 200) {
      throw AamApiException(res.statusCode, 'No se pudo descargar la plantilla.');
    }
    return res.bodyBytes;
  }

  // ---------- Cuentas ----------

  Future<List<Account>> listAccounts() async {
    final res = await _client.get(Uri.parse('$baseUrl/api/accounts'), headers: _headers(jsonBody: false));
    final list = _decode(res) as List<dynamic>;
    return list.map((e) => Account.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<Account> createAccount({
    required String username,
    required String fullName,
    required String password,
    required String role,
  }) async {
    final res = await _client.post(
      Uri.parse('$baseUrl/api/accounts'),
      headers: _headers(),
      body: jsonEncode({'username': username, 'full_name': fullName, 'password': password, 'role': role}),
    );
    return Account.fromJson(_decode(res) as Map<String, dynamic>);
  }

  /// [password] vacío o null = no se cambia.
  Future<Account> updateAccount(
    String id, {
    required String username,
    required String fullName,
    required bool isActive,
    String? password,
  }) async {
    final res = await _client.put(
      Uri.parse('$baseUrl/api/accounts/$id'),
      headers: _headers(),
      body: jsonEncode({
        'username': username,
        'full_name': fullName,
        'is_active': isActive,
        if (password != null && password.isNotEmpty) 'password': password,
      }),
    );
    return Account.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<void> deleteAccount(String id) async {
    final res = await _client.delete(Uri.parse('$baseUrl/api/accounts/$id'), headers: _headers(jsonBody: false));
    _decode(res);
  }

  Future<Account> setPreceptorCourses(String id, List<String> courseIds) async {
    final res = await _client.put(
      Uri.parse('$baseUrl/api/accounts/$id/courses'),
      headers: _headers(),
      body: jsonEncode({'course_ids': courseIds}),
    );
    return Account.fromJson(_decode(res) as Map<String, dynamic>);
  }

  // ---------- Grupos de taller ----------

  Future<List<WorkshopGroup>> listWorkshopGroups(String courseId) async {
    final res = await _client.get(
      Uri.parse('$baseUrl/api/courses/$courseId/workshop-groups'),
      headers: _headers(jsonBody: false),
    );
    final list = _decode(res) as List<dynamic>;
    return list.map((e) => WorkshopGroup.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Agrega el siguiente grupo del curso (la letra la asigna el backend).
  Future<WorkshopGroup> createWorkshopGroup(String courseId) async {
    final res = await _client.post(
      Uri.parse('$baseUrl/api/courses/$courseId/workshop-groups'),
      headers: _headers(jsonBody: false),
    );
    return WorkshopGroup.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<void> deleteWorkshopGroup(String groupId) async {
    final res = await _client.delete(Uri.parse('$baseUrl/api/workshop-groups/$groupId'), headers: _headers(jsonBody: false));
    _decode(res);
  }

  /// [groupId] null = quitar al alumno de su grupo.
  Future<Student> setStudentWorkshopGroup(String studentId, String? groupId) async {
    final res = await _client.put(
      Uri.parse('$baseUrl/api/students/$studentId/workshop-group'),
      headers: _headers(),
      body: jsonEncode({'workshop_group_id': groupId}),
    );
    return Student.fromJson(_decode(res) as Map<String, dynamic>);
  }

  // ---------- Panel de preceptores ----------

  /// Cursos asignados al preceptor, con la asistencia de hoy.
  Future<(String, List<PreceptorCourse>)> precCourses() async {
    final res = await _client.get(Uri.parse('$baseUrl/api/preceptor/courses'), headers: _headers(jsonBody: false));
    final data = _decode(res) as Map<String, dynamic>;
    final list = [for (final c in (data['courses'] as List<dynamic>? ?? const [])) PreceptorCourse.fromJson(c as Map<String, dynamic>)];
    return ((data['date'] ?? '').toString(), list);
  }

  Future<DayAttendance> precDayAttendance(String courseId, {String? date}) async {
    final uri = Uri.parse('$baseUrl/api/preceptor/courses/$courseId/attendance')
        .replace(queryParameters: {if (date != null && date.isNotEmpty) 'date': date});
    final res = await _client.get(uri, headers: _headers(jsonBody: false));
    return DayAttendance.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<DayAttendanceRow> precSetAttendance(String courseId, String studentId, String status, {String? date}) async {
    final res = await _client.put(
      Uri.parse('$baseUrl/api/preceptor/courses/$courseId/attendance/$studentId'),
      headers: _headers(),
      body: jsonEncode({'status': status, 'date': ?date}),
    );
    return DayAttendanceRow.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<List<Student>> precCourseStudents(String courseId) async {
    final res = await _client.get(Uri.parse('$baseUrl/api/preceptor/courses/$courseId/students'), headers: _headers(jsonBody: false));
    return [for (final e in _decode(res) as List<dynamic>) Student.fromJson(e as Map<String, dynamic>)];
  }

  Future<StudentProfile> precStudentProfile(String studentId) async {
    final res = await _client.get(Uri.parse('$baseUrl/api/preceptor/students/$studentId'), headers: _headers(jsonBody: false));
    return StudentProfile.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<List<AttendanceHistoryItem>> precStudentHistory(String studentId, {int days = 60}) async {
    final res = await _client.get(
      Uri.parse('$baseUrl/api/preceptor/students/$studentId/attendance?days=$days'),
      headers: _headers(jsonBody: false),
    );
    return [for (final e in _decode(res) as List<dynamic>) AttendanceHistoryItem.fromJson(e as Map<String, dynamic>)];
  }

  Future<Student> precAssignBracelet(String studentId, String uid, {bool force = false}) async {
    final res = await _client.put(
      Uri.parse('$baseUrl/api/preceptor/students/$studentId/bracelet'),
      headers: _headers(),
      body: jsonEncode({'nfc_uid': uid, 'force_reassign': force}),
    );
    return Student.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<void> precUnlinkBracelet(String studentId) async {
    final res = await _client.delete(Uri.parse('$baseUrl/api/preceptor/students/$studentId/bracelet'), headers: _headers(jsonBody: false));
    _decode(res);
  }

  Future<List<EarlyDeparture>> precEarlyDepartures(String studentId) async {
    final res = await _client.get(
      Uri.parse('$baseUrl/api/preceptor/students/$studentId/early-departures'),
      headers: _headers(jsonBody: false),
    );
    return [for (final e in _decode(res) as List<dynamic>) EarlyDeparture.fromJson(e as Map<String, dynamic>)];
  }

  Future<EarlyDeparture> precCreateEarlyDeparture(String studentId, {required String time, required String reason}) async {
    final res = await _client.post(
      Uri.parse('$baseUrl/api/preceptor/students/$studentId/early-departures'),
      headers: _headers(),
      body: jsonEncode({'time': time, 'reason': reason}),
    );
    return EarlyDeparture.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<List<MedicalCertificate>> precCertificates(String studentId) async {
    final res = await _client.get(
      Uri.parse('$baseUrl/api/preceptor/students/$studentId/certificates'),
      headers: _headers(jsonBody: false),
    );
    return [for (final e in _decode(res) as List<dynamic>) MedicalCertificate.fromJson(e as Map<String, dynamic>)];
  }

  Future<MedicalCertificate> precCreateCertificate(
    String studentId, {
    required String startDate,
    required String endDate,
    String notes = '',
    String? fileName,
    String? contentType,
    Uint8List? fileBytes,
  }) async {
    final res = await _client.post(
      Uri.parse('$baseUrl/api/preceptor/students/$studentId/certificates'),
      headers: _headers(),
      body: jsonEncode({
        'start_date': startDate,
        'end_date': endDate,
        'notes': notes,
        if (fileBytes != null) ...{'file_name': fileName, 'content_type': contentType, 'file_base64': base64Encode(fileBytes)},
      }),
    );
    return MedicalCertificate.fromJson(_decode(res) as Map<String, dynamic>);
  }

  /// Descarga el archivo de un certificado (bytes y tipo).
  Future<(Uint8List, String)> precCertificateFile(String certificateId) async {
    final res = await _client.get(
      Uri.parse('$baseUrl/api/preceptor/certificates/$certificateId/file'),
      headers: _headers(jsonBody: false),
    );
    if (res.statusCode != 200) {
      _decode(res);
    }
    return (res.bodyBytes, res.headers['content-type'] ?? 'application/octet-stream');
  }

  // ---------- Perfil propio y avisos ----------

  Future<MyProfile> getMyProfile() async {
    final res = await _client.get(Uri.parse('$baseUrl/api/me/profile'), headers: _headers(jsonBody: false));
    return MyProfile.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<MyProfile> updateMyName(String fullName) async {
    final res = await _client.put(Uri.parse('$baseUrl/api/me/profile'), headers: _headers(), body: jsonEncode({'full_name': fullName}));
    return MyProfile.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<void> changeMyPassword(String current, String next) async {
    final res = await _client.put(
      Uri.parse('$baseUrl/api/me/password'),
      headers: _headers(),
      body: jsonEncode({'current_password': current, 'new_password': next}),
    );
    _decode(res);
  }

  /// Foto de perfil propia (null si no tiene).
  Future<Uint8List?> getMyAvatar() async {
    final res = await _client.get(Uri.parse('$baseUrl/api/me/avatar'), headers: _headers(jsonBody: false));
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) _decode(res);
    return res.bodyBytes;
  }

  Future<MyProfile> setMyAvatar(Uint8List bytes, String contentType) async {
    final res = await _client.put(
      Uri.parse('$baseUrl/api/me/avatar'),
      headers: _headers(),
      body: jsonEncode({'content_type': contentType, 'file_base64': base64Encode(bytes)}),
    );
    return MyProfile.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<Notice> precSendNotice(String message) async {
    final res = await _client.post(Uri.parse('$baseUrl/api/preceptor/notices'), headers: _headers(), body: jsonEncode({'message': message}));
    return Notice.fromJson(_decode(res) as Map<String, dynamic>);
  }

  Future<List<Notice>> precMyNotices() async {
    final res = await _client.get(Uri.parse('$baseUrl/api/preceptor/notices'), headers: _headers(jsonBody: false));
    return [for (final e in _decode(res) as List<dynamic>) Notice.fromJson(e as Map<String, dynamic>)];
  }

  /// Dirección: bandeja de avisos.
  Future<List<Notice>> listNotices() async {
    final res = await _client.get(Uri.parse('$baseUrl/api/notices'), headers: _headers(jsonBody: false));
    return [for (final e in _decode(res) as List<dynamic>) Notice.fromJson(e as Map<String, dynamic>)];
  }

  Future<Notice> readNotice(String id) async {
    final res = await _client.put(Uri.parse('$baseUrl/api/notices/$id/read'), headers: _headers(jsonBody: false));
    return Notice.fromJson(_decode(res) as Map<String, dynamic>);
  }

  /// Importación de alumnos desde la planilla (.xlsx o .csv). Con [confirm] en false
  /// solo devuelve la vista previa; en true crea el curso, los talleres y los alumnos.
  Future<ImportResult> importStudents(String fileName, Uint8List bytes, {required bool confirm}) async {
    final res = await _client.post(
      Uri.parse('$baseUrl/api/students/import'),
      headers: _headers(),
      body: jsonEncode({'file_name': fileName, 'file_base64': base64Encode(bytes), 'confirm': confirm}),
    );
    return ImportResult.fromJson(_decode(res) as Map<String, dynamic>);
  }

  // ---------- Estructura de cursos y fotos de cuentas (Dirección) ----------

  Future<List<YearDivisions>> getCourseStructure() async {
    final res = await _client.get(Uri.parse('$baseUrl/api/course-structure'), headers: _headers(jsonBody: false));
    return [for (final e in _decode(res) as List<dynamic>) YearDivisions.fromJson(e as Map<String, dynamic>)];
  }

  Future<void> setYearDivisions(int year, int divisions) async {
    final res = await _client.put(
      Uri.parse('$baseUrl/api/course-structure/$year'),
      headers: _headers(),
      body: jsonEncode({'divisions': divisions}),
    );
    _decode(res);
  }

  /// Foto de perfil de una cuenta (null si no tiene).
  Future<Uint8List?> getAccountAvatar(String accountId) async {
    final res = await _client.get(Uri.parse('$baseUrl/api/accounts/$accountId/avatar'), headers: _headers(jsonBody: false));
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) _decode(res);
    return res.bodyBytes;
  }

  /// Dirección cambia el estado de un aviso (pending | noted | resolved | ignored).
  Future<Notice> setNoticeStatus(String id, String status) async {
    final res = await _client.put(
      Uri.parse('$baseUrl/api/notices/$id/status'),
      headers: _headers(),
      body: jsonEncode({'status': status}),
    );
    return Notice.fromJson(_decode(res) as Map<String, dynamic>);
  }
}

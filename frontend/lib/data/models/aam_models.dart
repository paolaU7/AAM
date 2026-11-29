class AuthUser {
  const AuthUser({required this.id, required this.email, required this.fullName, required this.role});

  final String id;
  final String email;
  final String fullName;
  final String role;

  factory AuthUser.fromJson(Map<String, dynamic> j) => AuthUser(
    id: (j['id'] ?? '').toString(),
    email: (j['email'] ?? '').toString(),
    fullName: (j['full_name'] ?? '').toString(),
    role: (j['role'] ?? 'operator').toString(),
  );
}

class SchoolSettings {
  const SchoolSettings({
    required this.institutionName,
    required this.defaultStartTime,
    required this.lateToleranceMinutes,
    required this.absentAfterMinutes,
    required this.pairingTimeoutSeconds,
  });

  final String institutionName;
  final String defaultStartTime;
  final int lateToleranceMinutes;
  final int absentAfterMinutes;
  final int pairingTimeoutSeconds;

  factory SchoolSettings.fromJson(Map<String, dynamic> j) => SchoolSettings(
    institutionName: (j['institution_name'] ?? 'Escuela Técnica AAM').toString(),
    defaultStartTime: (j['default_start_time'] ?? '07:30').toString(),
    lateToleranceMinutes: (j['late_tolerance_minutes'] as num?)?.toInt() ?? 15,
    absentAfterMinutes: (j['absent_after_minutes'] as num?)?.toInt() ?? 60,
    pairingTimeoutSeconds: (j['pairing_timeout_seconds'] as num?)?.toInt() ?? 600,
  );

  Map<String, dynamic> toJson() => {
    'institution_name': institutionName,
    'default_start_time': defaultStartTime,
    'late_tolerance_minutes': lateToleranceMinutes,
    'absent_after_minutes': absentAfterMinutes,
    'pairing_timeout_seconds': pairingTimeoutSeconds,
  };
}

class Course {
  const Course({
    required this.id,
    required this.name,
    required this.shift,
    required this.yearLevel,
    required this.division,
    required this.startTime,
    required this.lateToleranceMinutes,
    required this.studentCount,
    required this.pairedCount,
    this.workshopGroupCount = 0,
  });

  final String id;
  final String name;
  final String shift;
  final int yearLevel;
  final String division;
  final String startTime;
  final int lateToleranceMinutes;
  final int studentCount;
  final int pairedCount;
  final int workshopGroupCount;

  factory Course.fromJson(Map<String, dynamic> j) => Course(
    id: (j['id'] ?? '').toString(),
    name: (j['name'] ?? '').toString(),
    shift: (j['shift'] ?? 'morning').toString(),
    yearLevel: (j['year_level'] as num?)?.toInt() ?? 1,
    division: (j['division'] ?? '1').toString(),
    startTime: (j['start_time'] ?? '07:30').toString(),
    lateToleranceMinutes: (j['late_tolerance_minutes'] as num?)?.toInt() ?? 15,
    studentCount: (j['student_count'] as num?)?.toInt() ?? 0,
    pairedCount: (j['paired_count'] as num?)?.toInt() ?? 0,
    workshopGroupCount: (j['workshop_group_count'] as num?)?.toInt() ?? 0,
  );
}

class Student {
  const Student({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.dni,
    required this.courseId,
    required this.courseName,
    this.nfcUid,
    this.workshopGroupId,
    this.workshopGroupName = '',
    this.isActive = true,
  });

  final String id;
  final String firstName;
  final String lastName;
  final String dni;
  final String courseId;
  final String courseName;
  final String? nfcUid;

  /// Grupo de taller del alumno (opcional, como máximo uno y de su propio curso).
  final String? workshopGroupId;
  final String workshopGroupName;
  final bool isActive;

  String get fullName => '$firstName $lastName'.trim();
  bool get hasCard => nfcUid != null && nfcUid!.isNotEmpty;
  bool get hasWorkshopGroup => workshopGroupId != null && workshopGroupId!.isNotEmpty;

  factory Student.fromJson(Map<String, dynamic> j) => Student(
    id: (j['id'] ?? '').toString(),
    firstName: (j['first_name'] ?? '').toString(),
    lastName: (j['last_name'] ?? '').toString(),
    dni: (j['dni'] ?? '').toString(),
    courseId: (j['course_id'] ?? '').toString(),
    courseName: (j['course_name'] ?? '').toString(),
    nfcUid: j['nfc_uid']?.toString(),
    workshopGroupId: j['workshop_group_id']?.toString(),
    workshopGroupName: (j['workshop_group_name'] ?? '').toString(),
    isActive: j['is_active'] as bool? ?? true,
  );
}

class Totem {
  Totem({
    required this.id,
    required this.name,
    required this.location,
    required this.apiKeyPrefix,
    required this.isRevoked,
    this.lastSeenAt,
    required this.online,
    required this.mode,
    required this.timeoutSeconds,
    required this.todayScans,
  });

  final String id;
  final String name;
  final String location;
  final String apiKeyPrefix;
  final bool isRevoked;
  DateTime? lastSeenAt;
  bool online;
  String mode;
  int timeoutSeconds;
  int todayScans;

  bool get isPairing => mode == 'pairing';

  String get formattedTimer {
    final m = (timeoutSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (timeoutSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  factory Totem.fromJson(Map<String, dynamic> j) => Totem(
    id: (j['id'] ?? '').toString(),
    name: (j['name'] ?? '').toString(),
    location: (j['location'] ?? '').toString(),
    apiKeyPrefix: (j['api_key_prefix'] ?? '').toString(),
    isRevoked: j['is_revoked'] as bool? ?? false,
    lastSeenAt: j['last_seen_at'] != null ? DateTime.tryParse(j['last_seen_at'].toString()) : null,
    online: j['online'] as bool? ?? false,
    mode: (j['mode'] ?? 'attendance').toString(),
    timeoutSeconds: (j['timeout_seconds'] as num?)?.toInt() ?? 0,
    todayScans: (j['today_scans'] as num?)?.toInt() ?? 0,
  );
}

class CreatedTotemResponse {
  const CreatedTotemResponse({required this.totem, required this.apiKey});

  final Totem totem;
  final String apiKey;

  factory CreatedTotemResponse.fromJson(Map<String, dynamic> j) =>
      CreatedTotemResponse(totem: Totem.fromJson(j['totem'] as Map<String, dynamic>), apiKey: (j['api_key'] ?? '').toString());
}

class AttendanceItem {
  const AttendanceItem({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.studentDni,
    required this.courseId,
    required this.courseName,
    this.totemId,
    required this.totemName,
    required this.status,
    required this.source,
    required this.entryTimestamp,
    required this.attendanceDate,
    required this.note,
  });

  final String id;
  final String studentId;
  final String studentName;
  final String studentDni;
  final String courseId;
  final String courseName;
  final String? totemId;
  final String totemName;
  final String status;
  final String source;
  final DateTime entryTimestamp;
  final String attendanceDate;
  final String note;

  factory AttendanceItem.fromJson(Map<String, dynamic> j) => AttendanceItem(
    id: (j['id'] ?? '').toString(),
    studentId: (j['student_id'] ?? '').toString(),
    studentName: (j['student_name'] ?? '').toString(),
    studentDni: (j['student_dni'] ?? '').toString(),
    courseId: (j['course_id'] ?? '').toString(),
    courseName: (j['course_name'] ?? '').toString(),
    totemId: j['totem_id']?.toString(),
    totemName: (j['totem_name'] ?? 'Tótem').toString(),
    status: (j['status'] ?? 'present').toString(),
    source: (j['source'] ?? 'nfc').toString(),
    entryTimestamp: DateTime.tryParse((j['entry_timestamp'] ?? '').toString()) ?? DateTime.now(),
    attendanceDate: (j['attendance_date'] ?? '').toString(),
    note: (j['note'] ?? '').toString(),
  );
}

class CourseStat {
  const CourseStat({
    required this.courseId,
    required this.courseName,
    required this.total,
    required this.present,
    required this.late,
    required this.absent,
  });

  final String courseId;
  final String courseName;
  final int total;
  final int present;
  final int late;
  final int absent;

  factory CourseStat.fromJson(Map<String, dynamic> j) => CourseStat(
    courseId: (j['course_id'] ?? '').toString(),
    courseName: (j['course_name'] ?? '').toString(),
    total: (j['total'] as num?)?.toInt() ?? 0,
    present: (j['present'] as num?)?.toInt() ?? 0,
    late: (j['late'] as num?)?.toInt() ?? 0,
    absent: (j['absent'] as num?)?.toInt() ?? 0,
  );
}

class DashboardSummary {
  const DashboardSummary({
    required this.date,
    required this.totalStudents,
    required this.pairedStudents,
    required this.presentCount,
    required this.lateCount,
    required this.absentCount,
    required this.totalTotems,
    required this.onlineTotems,
    required this.pairingTotems,
    required this.courseBreakdown,
    required this.recentRecords,
  });

  final String date;
  final int totalStudents;
  final int pairedStudents;
  final int presentCount;
  final int lateCount;
  final int absentCount;
  final int totalTotems;
  final int onlineTotems;
  final int pairingTotems;
  final List<CourseStat> courseBreakdown;
  final List<AttendanceItem> recentRecords;

  factory DashboardSummary.fromJson(Map<String, dynamic> j) => DashboardSummary(
    date: (j['date'] ?? '').toString(),
    totalStudents: (j['total_students'] as num?)?.toInt() ?? 0,
    pairedStudents: (j['paired_students'] as num?)?.toInt() ?? 0,
    presentCount: (j['present_count'] as num?)?.toInt() ?? 0,
    lateCount: (j['late_count'] as num?)?.toInt() ?? 0,
    absentCount: (j['absent_count'] as num?)?.toInt() ?? 0,
    totalTotems: (j['total_totems'] as num?)?.toInt() ?? 0,
    onlineTotems: (j['online_totems'] as num?)?.toInt() ?? 0,
    pairingTotems: (j['pairing_totems'] as num?)?.toInt() ?? 0,
    courseBreakdown: ((j['course_breakdown'] as List?) ?? const [])
        .map((e) => CourseStat.fromJson(e as Map<String, dynamic>))
        .toList(),
    recentRecords: ((j['recent_records'] as List?) ?? const [])
        .map((e) => AttendanceItem.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class PreviousOwnerInfo {
  const PreviousOwnerInfo({required this.studentId, required this.studentName, required this.dni, required this.courseName});

  final String studentId;
  final String studentName;
  final String dni;
  final String courseName;

  factory PreviousOwnerInfo.fromJson(Map<String, dynamic> j) => PreviousOwnerInfo(
    studentId: (j['student_id'] ?? '').toString(),
    studentName: (j['student_name'] ?? '').toString(),
    dni: (j['dni'] ?? '').toString(),
    courseName: (j['course_name'] ?? '').toString(),
  );
}

class LiveScanState {
  LiveScanState({this.scannedUid = '', this.previousOwner, this.scannedAt});

  String scannedUid;
  PreviousOwnerInfo? previousOwner;
  DateTime? scannedAt;
}

class PairingHistoryEntry {
  const PairingHistoryEntry({
    required this.totemId,
    required this.studentName,
    required this.courseName,
    required this.cardUid,
    required this.pairedAt,
  });

  final String totemId;
  final String studentName;
  final String courseName;
  final String cardUid;
  final DateTime pairedAt;
}

/// Cuenta de usuario del panel. role: 'admin' (dirección) u 'operator' (preceptor).
class Account {
  const Account({
    required this.id,
    required this.username,
    required this.fullName,
    required this.role,
    required this.isActive,
    required this.courseIds,
    this.hasAvatar = false,
  });

  final String id;
  final String username;
  final String fullName;
  final String role;
  final bool isActive;
  final List<String> courseIds;
  final bool hasAvatar;

  bool get isAdmin => role == 'admin';

  factory Account.fromJson(Map<String, dynamic> j) => Account(
    id: (j['id'] ?? '').toString(),
    username: (j['username'] ?? '').toString(),
    fullName: (j['full_name'] ?? '').toString(),
    role: (j['role'] ?? 'operator').toString(),
    isActive: j['is_active'] as bool? ?? true,
    courseIds: [for (final c in (j['course_ids'] as List<dynamic>? ?? const [])) c.toString()],
    hasAvatar: j['has_avatar'] as bool? ?? false,
  );
}

/// Grupo de taller de un curso (Taller A, Taller B...).
class WorkshopGroup {
  const WorkshopGroup({
    required this.id,
    required this.courseId,
    required this.label,
    required this.name,
    required this.studentCount,
  });

  final String id;
  final String courseId;
  final String label;
  final String name;
  final int studentCount;

  factory WorkshopGroup.fromJson(Map<String, dynamic> j) => WorkshopGroup(
    id: (j['id'] ?? '').toString(),
    courseId: (j['course_id'] ?? '').toString(),
    label: (j['label'] ?? '').toString(),
    name: (j['name'] ?? '').toString(),
    studentCount: (j['student_count'] as num?)?.toInt() ?? 0,
  );
}

/// Fila de la planilla de importación de alumnos.
class ImportRow {
  const ImportRow({
    required this.line,
    required this.dni,
    required this.firstName,
    required this.lastName,
    required this.group,
    required this.action,
    required this.error,
  });

  final int line;
  final String dni;
  final String firstName;
  final String lastName;
  final String group;

  /// create | update | error
  final String action;
  final String error;

  factory ImportRow.fromJson(Map<String, dynamic> j) => ImportRow(
    line: (j['row'] as num?)?.toInt() ?? 0,
    dni: (j['dni'] ?? '').toString(),
    firstName: (j['first_name'] ?? '').toString(),
    lastName: (j['last_name'] ?? '').toString(),
    group: (j['group'] ?? '').toString(),
    action: (j['action'] ?? '').toString(),
    error: (j['error'] ?? '').toString(),
  );
}

/// Resultado (vista previa o importación) de la planilla de alumnos.
class ImportResult {
  const ImportResult({
    required this.courseName,
    required this.courseExists,
    required this.groupsToCreate,
    required this.rows,
    required this.toCreate,
    required this.toUpdate,
    required this.withErrors,
    required this.applied,
    required this.created,
    required this.updated,
    required this.applyFailures,
  });

  final String courseName;
  final bool courseExists;
  final List<String> groupsToCreate;
  final List<ImportRow> rows;
  final int toCreate;
  final int toUpdate;
  final int withErrors;
  final bool applied;
  final int created;
  final int updated;
  final List<ImportRow> applyFailures;

  factory ImportResult.fromJson(Map<String, dynamic> j) {
    int n(String k) => (j[k] as num?)?.toInt() ?? 0;
    List<ImportRow> rows(String k) => [
      for (final r in (j[k] as List<dynamic>? ?? const [])) ImportRow.fromJson(r as Map<String, dynamic>),
    ];
    return ImportResult(
      courseName: (j['course_name'] ?? '').toString(),
      courseExists: j['course_exists'] as bool? ?? false,
      groupsToCreate: [for (final g in (j['groups_to_create'] as List<dynamic>? ?? const [])) g.toString()],
      rows: rows('rows'),
      toCreate: n('to_create'),
      toUpdate: n('to_update'),
      withErrors: n('with_errors'),
      applied: j['applied'] as bool? ?? false,
      created: n('created'),
      updated: n('updated'),
      applyFailures: rows('apply_failures'),
    );
  }
}

/// Cantidad de divisiones configuradas para un año (los 7 años son fijos).
class YearDivisions {
  const YearDivisions({required this.year, required this.divisions});
  final int year;
  final int divisions;

  factory YearDivisions.fromJson(Map<String, dynamic> j) =>
      YearDivisions(year: (j['year'] as num?)?.toInt() ?? 1, divisions: (j['divisions'] as num?)?.toInt() ?? 3);
}

import 'aam_models.dart';

DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse(v.toString());
int _int(dynamic v) => (v as num?)?.toInt() ?? 0;
String _str(dynamic v) => (v ?? '').toString();

/// Curso asignado al preceptor, con la asistencia de hoy.
class PreceptorCourse {
  const PreceptorCourse({
    required this.course,
    required this.hasClassesToday,
    required this.present,
    required this.late,
    required this.absent,
  });

  final Course course;
  final bool hasClassesToday;
  final int present;
  final int late;
  final int absent;

  factory PreceptorCourse.fromJson(Map<String, dynamic> j) => PreceptorCourse(
    course: Course.fromJson(j),
    hasClassesToday: j['has_classes_today'] as bool? ?? false,
    present: _int(j['today_present']),
    late: _int(j['today_late']),
    absent: _int(j['today_absent']),
  );
}

/// Situación de un alumno en un día.
class DayAttendanceRow {
  const DayAttendanceRow({
    required this.studentId,
    required this.firstName,
    required this.lastName,
    required this.dni,
    required this.workshopGroupName,
    required this.hasBracelet,
    required this.recordId,
    required this.status,
    required this.source,
    required this.entryTimestamp,
    required this.automatic,
    required this.modifiedBy,
    required this.earlyDepartureAt,
  });

  final String studentId;
  final String firstName;
  final String lastName;
  final String dni;
  final String workshopGroupName;
  final bool hasBracelet;
  final String? recordId;
  final String status;
  final String source;
  final DateTime? entryTimestamp;

  /// Lo registró un tótem y nadie lo modificó.
  final bool automatic;

  /// Preceptor que cargó o corrigió el registro.
  final String modifiedBy;
  final DateTime? earlyDepartureAt;

  String get fullName => '$lastName, $firstName';
  bool get hasRecord => recordId != null;

  /// Para el preceptor: presente, tarde o ausente (todo lo demás cuenta como ausente).
  String get simpleStatus => switch (status) {
    'present' => 'present',
    'late' => 'late',
    _ => 'absent',
  };

  factory DayAttendanceRow.fromJson(Map<String, dynamic> j) => DayAttendanceRow(
    studentId: _str(j['student_id']),
    firstName: _str(j['first_name']),
    lastName: _str(j['last_name']),
    dni: _str(j['dni']),
    workshopGroupName: _str(j['workshop_group_name']),
    hasBracelet: j['has_bracelet'] as bool? ?? false,
    recordId: j['record_id']?.toString(),
    status: _str(j['status']).isEmpty ? 'absent' : _str(j['status']),
    source: _str(j['source']),
    entryTimestamp: _date(j['entry_timestamp']),
    automatic: j['automatic'] as bool? ?? false,
    modifiedBy: _str(j['modified_by']),
    earlyDepartureAt: _date(j['early_departure_at']),
  );
}

/// Asistencia de un curso en una fecha.
class DayAttendance {
  const DayAttendance({
    required this.courseId,
    required this.courseName,
    required this.date,
    required this.total,
    required this.present,
    required this.late,
    required this.absent,
    required this.rows,
  });

  final String courseId;
  final String courseName;
  final String date;
  final int total;
  final int present;
  final int late;
  final int absent;
  final List<DayAttendanceRow> rows;

  factory DayAttendance.fromJson(Map<String, dynamic> j) => DayAttendance(
    courseId: _str(j['course_id']),
    courseName: _str(j['course_name']),
    date: _str(j['date']),
    total: _int(j['total']),
    present: _int(j['present']),
    late: _int(j['late']),
    absent: _int(j['absent']),
    rows: [for (final r in (j['students'] as List<dynamic>? ?? const [])) DayAttendanceRow.fromJson(r as Map<String, dynamic>)],
  );

  /// Reemplaza una fila y recalcula los totales (actualización inmediata en pantalla).
  DayAttendance withRow(DayAttendanceRow row) {
    final rows = [for (final r in this.rows) r.studentId == row.studentId ? row : r];
    var p = 0, l = 0, a = 0;
    for (final r in rows) {
      switch (r.simpleStatus) {
        case 'present':
          p++;
        case 'late':
          l++;
        default:
          a++;
      }
    }
    return DayAttendance(
      courseId: courseId,
      courseName: courseName,
      date: date,
      total: rows.length,
      present: p,
      late: l,
      absent: a,
      rows: rows,
    );
  }
}

/// Ficha del alumno.
class StudentProfile {
  const StudentProfile({
    required this.student,
    required this.birthDate,
    required this.isRepeating,
    required this.statsFrom,
    required this.present,
    required this.late,
    required this.absent,
    required this.earlyDepartures,
    required this.certificates,
  });

  final Student student;
  final String? birthDate;
  final bool isRepeating;
  final String statsFrom;
  final int present;
  final int late;
  final int absent;
  final int earlyDepartures;
  final int certificates;

  factory StudentProfile.fromJson(Map<String, dynamic> j) {
    final stats = j['stats'] as Map<String, dynamic>? ?? const {};
    return StudentProfile(
      student: Student.fromJson(j),
      birthDate: j['birth_date']?.toString(),
      isRepeating: j['is_repeating'] as bool? ?? false,
      statsFrom: _str(stats['from_date']),
      present: _int(stats['present']),
      late: _int(stats['late']),
      absent: _int(stats['absent']),
      earlyDepartures: _int(j['early_departures_count']),
      certificates: _int(j['certificates_count']),
    );
  }
}

/// Registro del historial de asistencia de un alumno.
class AttendanceHistoryItem {
  const AttendanceHistoryItem({
    required this.date,
    required this.status,
    required this.source,
    required this.entryTimestamp,
    required this.totemName,
    required this.recordedByName,
  });

  final String date;
  final String status;
  final String source;
  final DateTime entryTimestamp;
  final String totemName;
  final String recordedByName;

  factory AttendanceHistoryItem.fromJson(Map<String, dynamic> j) => AttendanceHistoryItem(
    date: _str(j['attendance_date']),
    status: _str(j['status']),
    source: _str(j['source']),
    entryTimestamp: _date(j['entry_timestamp']) ?? DateTime.now(),
    totemName: _str(j['totem_name']),
    recordedByName: _str(j['recorded_by_name']),
  );
}

class EarlyDeparture {
  const EarlyDeparture({
    required this.id,
    required this.date,
    required this.time,
    required this.reason,
    required this.registeredBy,
  });

  final String id;
  final String date;
  final DateTime time;
  final String reason;
  final String registeredBy;

  factory EarlyDeparture.fromJson(Map<String, dynamic> j) => EarlyDeparture(
    id: _str(j['id']),
    date: _str(j['date']),
    time: _date(j['departure_time']) ?? DateTime.now(),
    reason: _str(j['reason']),
    registeredBy: _str(j['registered_by']),
  );
}

class MedicalCertificate {
  const MedicalCertificate({
    required this.id,
    required this.startDate,
    required this.endDate,
    required this.notes,
    required this.fileName,
    required this.hasFile,
    required this.uploadedBy,
  });

  final String id;
  final String startDate;
  final String endDate;
  final String notes;
  final String fileName;
  final bool hasFile;
  final String uploadedBy;

  factory MedicalCertificate.fromJson(Map<String, dynamic> j) => MedicalCertificate(
    id: _str(j['id']),
    startDate: _str(j['start_date']),
    endDate: _str(j['end_date']),
    notes: _str(j['notes']),
    fileName: _str(j['file_name']),
    hasFile: j['has_file'] as bool? ?? false,
    uploadedBy: _str(j['uploaded_by']),
  );
}

/// Datos del propio usuario (perfil editable).
class MyProfile {
  const MyProfile({required this.id, required this.username, required this.fullName, required this.role, required this.hasAvatar});

  final String id;
  final String username;
  final String fullName;
  final String role;
  final bool hasAvatar;

  factory MyProfile.fromJson(Map<String, dynamic> j) => MyProfile(
    id: _str(j['id']),
    username: _str(j['username']),
    fullName: _str(j['full_name']),
    role: _str(j['role']),
    hasAvatar: j['has_avatar'] as bool? ?? false,
  );
}

/// Aviso de un preceptor a Dirección.
class Notice {
  const Notice({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.message,
    required this.createdAt,
    required this.readAt,
    required this.readBy,
    this.status = 'pending',
    this.statusUpdatedAt,
    this.statusBy = '',
  });

  final String id;
  final String senderId;
  final String senderName;
  final String message;
  final DateTime createdAt;
  final DateTime? readAt;
  final String readBy;

  /// Gestión de Dirección: pending | noted ("A tener en cuenta") | resolved | ignored.
  final String status;
  final DateTime? statusUpdatedAt;
  final String statusBy;

  bool get isRead => readAt != null;
  bool get isPending => status == 'pending';
  bool get isNoted => status == 'noted';

  factory Notice.fromJson(Map<String, dynamic> j) => Notice(
    id: _str(j['id']),
    senderId: _str(j['sender_id']),
    senderName: _str(j['sender_name']),
    message: _str(j['message']),
    createdAt: _date(j['created_at']) ?? DateTime.now(),
    readAt: _date(j['read_at']),
    readBy: _str(j['read_by']),
    status: _str(j['status']).isEmpty ? 'pending' : _str(j['status']),
    statusUpdatedAt: _date(j['status_updated_at']),
    statusBy: _str(j['status_by']),
  );
}

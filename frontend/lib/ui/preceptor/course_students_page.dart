import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../data/models/aam_models.dart';
import '../../data/services/aam_api_client.dart';
import 'course_attendance_page.dart';
import 'prec_common.dart';
import 'student_profile_page.dart';

/// Alumnos de un curso con búsqueda por nombre o apellido.
class CourseStudentsPage extends StatefulWidget {
  const CourseStudentsPage({super.key, required this.api, required this.courseId, required this.courseName});

  final AamApiClient api;
  final String courseId;
  final String courseName;

  @override
  State<CourseStudentsPage> createState() => _CourseStudentsPageState();
}

class _CourseStudentsPageState extends State<CourseStudentsPage> {
  List<Student>? _students;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await widget.api.precCourseStudents(widget.courseId);
      list.sort((a, b) => '${a.lastName} ${a.firstName}'.toLowerCase().compareTo('${b.lastName} ${b.firstName}'.toLowerCase()));
      if (mounted) {
        setState(() {
          _students = list;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  /// Búsqueda sin distinguir mayúsculas ni tildes.
  static String _norm(String s) {
    const from = 'áéíóúüñÁÉÍÓÚÜÑ';
    const to = 'aeiouunAEIOUUN';
    final b = StringBuffer();
    for (final ch in s.split('')) {
      final i = from.indexOf(ch);
      b.write(i >= 0 ? to[i] : ch);
    }
    return b.toString().toLowerCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final all = _students;
    final q = _norm(_query.trim());
    final visible = all == null
        ? const <Student>[]
        : all.where((s) => q.isEmpty || _norm('${s.firstName} ${s.lastName} ${s.lastName} ${s.firstName}').contains(q)).toList();

    return AamBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          title: Text(widget.courseName, style: theme.displayText(size: 26)),
          actions: [
            IconButton(
              tooltip: 'Asistencia de hoy',
              icon: const Icon(Icons.fact_check_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CourseAttendancePage(api: widget.api, courseId: widget.courseId, courseName: widget.courseName),
                ),
              ),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              PrecWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      onChanged: (v) => setState(() => _query = v),
                      textInputAction: TextInputAction.search,
                      decoration: const InputDecoration(
                        hintText: 'Buscar por nombre o apellido',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (all == null)
                      _error != null
                          ? PrecEmpty(
                              icon: Icons.error_outline_rounded,
                              title: 'No se pudieron cargar los alumnos',
                              message: _error,
                              action: OutlinedButton(onPressed: _load, child: const Text('Reintentar')),
                            )
                          : const Padding(
                              padding: EdgeInsets.all(48),
                              child: Center(child: CircularProgressIndicator()),
                            )
                    else if (all.isEmpty)
                      const PrecEmpty(icon: Icons.people_outline_rounded, title: 'Este curso no tiene alumnos cargados')
                    else if (visible.isEmpty)
                      PrecEmpty(icon: Icons.search_off_rounded, title: 'No hay alumnos que coincidan con "$_query"')
                    else ...[
                      Text(
                        q.isEmpty ? '${all.length} alumnos' : '${visible.length} de ${all.length} alumnos',
                        style: theme.uiText(size: 13, color: theme.textSec),
                      ),
                      const SizedBox(height: 8),
                      for (final s in visible)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: Colors.white.withValues(alpha: 0.05),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(color: theme.border),
                            ),
                            child: ListTile(
                              minVerticalPadding: 12,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              leading: CircleAvatar(
                                backgroundColor: AamColors.primary.withValues(alpha: 0.25),
                                child: Text(
                                  (s.firstName.isEmpty ? '?' : s.firstName[0]) + (s.lastName.isEmpty ? '' : s.lastName[0]),
                                  style: theme.uiText(size: 14, weight: FontWeight.w700),
                                ),
                              ),
                              title: Text(
                                '${s.lastName}, ${s.firstName}',
                                style: theme.uiText(size: 15, weight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                [
                                  if (s.dni.isNotEmpty) 'DNI ${s.dni}',
                                  if (s.hasWorkshopGroup) s.workshopGroupName,
                                  s.hasCard ? 'Con pulsera' : 'Sin pulsera',
                                ].join(' · '),
                                style: theme.uiText(size: 12.5, color: theme.textSec),
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => StudentProfilePage(api: widget.api, studentId: s.id),
                                  ),
                                );
                                _load();
                              },
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

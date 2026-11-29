import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/aam_models.dart';
import '../../state/aam_controller.dart';
import 'import_students_dialog.dart';
import 'workshop_groups_dialog.dart';

/// Sección "Alumnos y cursos": dos apartados, Alumnos y Cursos.
class StudentsCoursesPanel extends StatefulWidget {
  const StudentsCoursesPanel({super.key, required this.controller});

  final AamController controller;

  @override
  State<StudentsCoursesPanel> createState() => _StudentsCoursesPanelState();
}

class _StudentsCoursesPanelState extends State<StudentsCoursesPanel> {
  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(40, 8, 40, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AamSectionHeader(
            title: 'Alumnos y cursos',
            subtitle: 'Cargá alumnos, organizalos por curso y administrá los cursos de la escuela.',
          ),
          const SizedBox(height: 16),
          SegmentedButton<int>(
            segments: [
              ButtonSegment(
                value: 0,
                label: Text('Alumnos (${widget.controller.students.length})'),
                icon: const Icon(Icons.people_outline_rounded),
              ),
              ButtonSegment(
                value: 1,
                label: Text('Cursos (${widget.controller.courses.length})'),
                icon: const Icon(Icons.class_outlined),
              ),
            ],
            selected: {widget.controller.studentsCoursesTab},
            onSelectionChanged: (s) => widget.controller.setStudentsCoursesTab(s.first),
          ),
          const SizedBox(height: 18),
          if (widget.controller.studentsCoursesTab == 0)
            _StudentsTab(controller: widget.controller)
          else
            _CoursesTab(controller: widget.controller),
          if (widget.controller.errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(widget.controller.errorMessage!, style: theme.uiText(color: AamColors.danger)),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Alumnos
// ---------------------------------------------------------------------------

class _StudentsTab extends StatefulWidget {
  const _StudentsTab({required this.controller});
  final AamController controller;

  @override
  State<_StudentsTab> createState() => _StudentsTabState();
}

/// Valor del filtro de taller para "alumnos sin grupo asignado".
const _noGroup = '__sin_grupo__';

class _StudentsTabState extends State<_StudentsTab> {
  AamController get controller => widget.controller;

  // Filtros combinables: 0 / '' = todos.
  int _year = 0;
  int _division = 0;
  String _group = '';

  bool get _filtering => _year != 0 || _division != 0 || _group.isNotEmpty;

  Map<String, Course> get _courseById => {for (final c in controller.courses) c.id: c};

  /// Curso del año y división elegidos (si existe).
  Course? get _selectedCourse {
    if (_year == 0 || _division == 0) return null;
    for (final c in controller.courses) {
      if (c.yearLevel == _year && c.division == '$_division') return c;
    }
    return null;
  }

  /// Divisiones del año elegido: las configuradas y las de cursos ya creados.
  List<int> get _divisionOptions {
    if (_year == 0) return const [];
    var max = controller.divisionsByYear[_year] ?? 3;
    for (final c in controller.courses) {
      final d = int.tryParse(c.division) ?? 0;
      if (c.yearLevel == _year && d > max) max = d;
    }
    return [for (var d = 1; d <= max; d++) d];
  }

  bool _matchesCourse(Student s, Map<String, Course> byId) {
    if (_year == 0) return true;
    final c = byId[s.courseId];
    if (c == null || c.yearLevel != _year) return false;
    return _division == 0 || c.division == '$_division';
  }

  /// Grupos de taller disponibles: los del curso elegido o los presentes en el año/división.
  List<String> _groupOptions(Map<String, Course> byId) {
    final names = <String>{};
    final course = _selectedCourse;
    if (course != null) {
      for (final g in controller.workshopGroups[course.id] ?? const <WorkshopGroup>[]) {
        names.add(g.name);
      }
    }
    for (final s in controller.students) {
      if (s.hasWorkshopGroup && _matchesCourse(s, byId)) names.add(s.workshopGroupName);
    }
    return names.toList()..sort();
  }

  void _setYear(int y) => setState(() {
    _year = y;
    _division = 0;
    if (_group != _noGroup) _group = '';
  });

  void _setDivision(int d) {
    setState(() {
      _division = d;
      if (_group != _noGroup) _group = '';
    });
    // Trae los grupos del curso (incluye grupos todavía vacíos).
    final course = _selectedCourse;
    if (course != null && !controller.workshopGroups.containsKey(course.id)) {
      controller.loadWorkshopGroups(course.id).then((_) {
        if (mounted) setState(() {});
      }).catchError((_) {});
    }
  }

  void _clearFilters() => setState(() {
    _year = 0;
    _division = 0;
    _group = '';
  });

  Widget _filters(AamThemeController theme, Map<String, Course> byId, int shown, int total) {
    final groups = _groupOptions(byId);
    return LayoutBuilder(
      builder: (context, constraints) {
        // En celular cada filtro ocupa el ancho completo.
        final narrow = constraints.maxWidth < 560;
        double w(double desktop) => narrow ? constraints.maxWidth : desktop;
        return Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: w(150),
              child: DropdownButtonFormField<int>(
                key: ValueKey('anio-$_year'),
                initialValue: _year,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Año', isDense: true),
                items: [
                  const DropdownMenuItem(value: 0, child: Text('Todos')),
                  for (var y = 1; y <= 7; y++) DropdownMenuItem(value: y, child: Text('$y.º año')),
                ],
                onChanged: (v) => _setYear(v ?? 0),
              ),
            ),
            SizedBox(
              width: w(170),
              child: DropdownButtonFormField<int>(
                key: ValueKey('division-$_year-$_division'),
                initialValue: _division,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'División',
                  isDense: true,
                  helperText: _year == 0 && !narrow ? 'Elegí un año' : null,
                ),
                items: [
                  const DropdownMenuItem(value: 0, child: Text('Todas')),
                  for (final d in _divisionOptions) DropdownMenuItem(value: d, child: Text('$d.ª división')),
                ],
                onChanged: _year == 0 ? null : (v) => _setDivision(v ?? 0),
              ),
            ),
            SizedBox(
              width: w(200),
              child: DropdownButtonFormField<String>(
                key: ValueKey('taller-$_year-$_division-$_group-${groups.length}'),
                initialValue: _group == _noGroup || groups.contains(_group) ? _group : '',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Grupo de taller', isDense: true),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Todos')),
                  for (final g in groups) DropdownMenuItem(value: g, child: Text(g, overflow: TextOverflow.ellipsis)),
                  const DropdownMenuItem(value: _noGroup, child: Text('Sin grupo asignado')),
                ],
                onChanged: (v) => setState(() => _group = v ?? ''),
              ),
            ),
            if (_filtering)
              TextButton.icon(
                onPressed: _clearFilters,
                icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                label: const Text('Limpiar filtros'),
              ),
            Text(
              _filtering || controller.searchQuery.trim().isNotEmpty
                  ? 'Mostrando $shown de $total alumnos'
                  : '$total alumnos',
              style: theme.uiText(size: 12.5, color: theme.textSec),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openCreateStudent(BuildContext context) async {
    if (controller.courses.isEmpty) {
      showAamSnack(context, 'Primero creá al menos un curso en el apartado "Cursos".', isError: true);
      return;
    }
    String courseId = controller.courses.first.id;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AamTextControllers(
        initialTexts: ['', '', ''],
        builder: (ctx, c) {
          final firstCtrl = c[0];
          final lastCtrl = c[1];
          final dniCtrl = c[2];
          return StatefulBuilder(
            builder: (ctx, setModalState) => AlertDialog(
              title: const Text('Nuevo alumno'),
              content: SizedBox(
                width: 390,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: firstCtrl,
                      decoration: const InputDecoration(labelText: 'Nombre'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: lastCtrl,
                      decoration: const InputDecoration(labelText: 'Apellido'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: dniCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'DNI'),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: courseId,
                      decoration: const InputDecoration(labelText: 'Curso'),
                      items: [for (final c in controller.courses) DropdownMenuItem(value: c.id, child: Text(c.name))],
                      onChanged: (v) => setModalState(() => courseId = v ?? courseId),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
                ElevatedButton(
                  onPressed: () async {
                    try {
                      await controller.createStudent(
                        firstName: firstCtrl.text.trim(),
                        lastName: lastCtrl.text.trim(),
                        dni: dniCtrl.text.trim(),
                        courseId: courseId,
                      );
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                        showAamSnack(context, 'Alumno agregado.');
                      }
                    } catch (e) {
                      if (ctx.mounted) showAamSnack(ctx, e.toString(), isError: true);
                    }
                  },
                  child: const Text('Crear'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // Importación de alumnos por curso desde la planilla (Excel .xlsx o CSV).
  void _importExcel(BuildContext context) => showImportStudentsDialog(context, controller);

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final byId = _courseById;
    // Filtros (año, división, taller) combinados con la lupa de la barra superior.
    final students = [
      for (final s in controller.students)
        if (_matchesCourse(s, byId) &&
            (_group.isEmpty || (_group == _noGroup ? !s.hasWorkshopGroup : s.workshopGroupName == _group)) &&
            aamMatches(controller.searchQuery, [s.fullName, s.dni, s.courseName, s.workshopGroupName, s.nfcUid ?? '']))
          s,
    ];

    return AamCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AamCardHeader(
            title: 'Padrón de alumnos',
            subtitle: 'Agregá alumnos de a uno o importalos por curso desde un archivo Excel.',
            actions: [
              AamSecondaryButton(
                label: 'Importar desde Excel',
                icon: Icons.upload_file_rounded,
                onPressed: () => _importExcel(context),
              ),
              AamPrimaryButton(
                label: 'Agregar alumno',
                icon: Icons.person_add_alt_1_rounded,
                onPressed: () => _openCreateStudent(context),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (controller.students.isNotEmpty) ...[
            _filters(theme, byId, students.length, controller.students.length),
            const SizedBox(height: 14),
          ],
          if (students.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                controller.students.isEmpty
                    ? 'Todavía no hay alumnos cargados.'
                    : _filtering
                    ? 'Ningún alumno coincide con los filtros elegidos.'
                    : 'Ningún alumno coincide con "${controller.searchQuery}".',
                style: theme.uiText(color: theme.textSec),
              ),
            )
          else
            AamFullWidthTable(
              table: DataTable(
                columns: const [
                  DataColumn(label: Text('Alumno')),
                  DataColumn(label: Text('DNI')),
                  DataColumn(label: Text('Curso')),
                  DataColumn(label: Text('Taller')),
                  DataColumn(label: Text('Pulsera NFC')),
                  DataColumn(label: Text('Acciones')),
                ],
                rows: [
                  for (final s in students)
                    DataRow(
                      cells: [
                        DataCell(Text(s.fullName, style: theme.uiText(weight: FontWeight.w700))),
                        DataCell(Text(s.dni, style: theme.monoText(size: 12))),
                        DataCell(Text(s.courseName)),
                        DataCell(
                          s.hasWorkshopGroup
                              ? AamPill(label: s.workshopGroupName, color: AamColors.gold, icon: Icons.handyman_outlined)
                              : AamPill(label: 'Sin taller', color: theme.textSec),
                          onTap: () {
                            final course = controller.courses.where((c) => c.id == s.courseId).firstOrNull;
                            if (course != null) showWorkshopGroupsManager(context, controller, course);
                          },
                        ),
                        DataCell(
                          s.hasCard
                              ? AamPill(label: s.nfcUid!, color: AamColors.success, mono: true)
                              : AamPill(label: 'Sin vincular', color: theme.textSec),
                        ),
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Eliminar alumno',
                                onPressed: () async {
                                  final ok = await showAamConfirm(
                                    context,
                                    title: 'Eliminar alumno',
                                    message: '¿Eliminar a ${s.fullName}? Si tiene asistencias registradas no se podrá eliminar.',
                                    confirmLabel: 'Eliminar',
                                    danger: true,
                                  );
                                  if (!ok) return;
                                  try {
                                    await controller.deleteStudent(s.id);
                                    if (context.mounted) showAamSnack(context, 'Alumno eliminado.');
                                  } catch (e) {
                                    if (context.mounted) showAamSnack(context, e.toString(), isError: true);
                                  }
                                },
                                icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AamColors.danger),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Cursos
// ---------------------------------------------------------------------------

/// Igual que el backend (domain.CourseName): 1.º año, 1.ª división -> "1ro 1ra".
String courseNameFor(int year, int division) {
  String yearSuffix(int n) => switch (n) {
    1 || 3 => 'ro',
    2 => 'do',
    7 => 'mo',
    _ => 'to',
  };
  String divisionSuffix(int n) => switch (n) {
    1 || 3 => 'ra',
    2 => 'da',
    4 || 5 || 6 => 'ta',
    7 || 10 => 'ma',
    9 => 'na',
    _ => 'va',
  };
  return '$year${yearSuffix(year)} $division${divisionSuffix(division)}';
}

const _minDivisions = 3;
const _maxDivisions = 15;

/// Cursos organizados por año: los 7 años son fijos y cada uno tiene su cantidad de
/// divisiones (mínimo 3). Dentro de cada año se ven sus cursos y las divisiones que
/// todavía no tienen curso, para crearlos con un toque.
class _CoursesTab extends StatefulWidget {
  const _CoursesTab({required this.controller});
  final AamController controller;

  @override
  State<_CoursesTab> createState() => _CoursesTabState();
}

class _CoursesTabState extends State<_CoursesTab> {
  final Set<int> _busyYears = {};
  bool _generating = false;

  AamController get controller => widget.controller;

  Course? _courseFor(int year, int division) {
    for (final c in controller.courses) {
      if (c.yearLevel == year && c.division == '$division') return c;
    }
    return null;
  }

  Future<void> _setDivisions(int year, int n) async {
    setState(() => _busyYears.add(year));
    try {
      await controller.setYearDivisions(year, n);
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busyYears.remove(year));
    }
  }

  Future<void> _create(int year, int division) async {
    try {
      await controller.createCourse(yearLevel: year, division: division);
      if (mounted) showAamSnack(context, 'Curso ${courseNameFor(year, division)} creado.');
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    }
  }

  List<(int, int)> get _missing => [
    for (var y = 1; y <= 7; y++)
      for (var d = 1; d <= (controller.divisionsByYear[y] ?? _minDivisions); d++)
        if (_courseFor(y, d) == null) (y, d),
  ];

  Future<void> _generateMissing() async {
    final missing = _missing;
    if (missing.isEmpty) return;
    final ok = await showAamConfirm(
      context,
      title: 'Crear cursos faltantes',
      message: 'Se van a crear ${missing.length} curso(s) para completar las divisiones configuradas de cada año.',
      confirmLabel: 'Crear ${missing.length} curso(s)',
    );
    if (!ok) return;
    setState(() => _generating = true);
    var created = 0;
    String? firstError;
    for (final (y, d) in missing) {
      try {
        await controller.api.createCourse(yearLevel: y, division: d);
        created++;
      } catch (e) {
        firstError ??= e.toString();
      }
    }
    await controller.refreshAll();
    if (!mounted) return;
    setState(() => _generating = false);
    showAamSnack(
      context,
      firstError == null ? '$created curso(s) creado(s).' : '$created curso(s) creado(s). Error: $firstError',
      isError: firstError != null,
    );
  }

  Future<void> _delete(Course c) async {
    final ok = await showAamConfirm(
      context,
      title: 'Eliminar curso',
      message: '¿Eliminar el curso ${c.name}? Solo se puede eliminar si no tiene alumnos.',
      confirmLabel: 'Eliminar',
      danger: true,
    );
    if (!ok) return;
    try {
      await controller.deleteCourse(c.id);
      if (mounted) showAamSnack(context, 'Curso eliminado.');
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final query = controller.searchQuery.trim();
    final preceptorByCourse = <String, String>{
      for (final a in controller.accounts)
        if (!a.isAdmin)
          for (final c in a.courseIds) c: a.fullName,
    };
    final missingCount = _missing.length;

    return AamCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AamCardHeader(
            title: 'Cursos por año',
            subtitle:
                'Configurá cuántas divisiones tiene cada año (mínimo $_minDivisions). Los cursos se crean dentro de esas divisiones.',
            actions: [
              AamPrimaryButton(
                label: missingCount == 0 ? 'Cursos completos' : 'Crear cursos faltantes ($missingCount)',
                icon: Icons.auto_awesome_motion_outlined,
                loading: _generating,
                onPressed: missingCount == 0 ? null : _generateMissing,
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (var year = 1; year <= 7; year++) ..._yearSection(theme, year, query, preceptorByCourse),
        ],
      ),
    );
  }

  List<Widget> _yearSection(AamThemeController theme, int year, String query, Map<String, String> preceptorByCourse) {
    final divisions = controller.divisionsByYear[year] ?? _minDivisions;
    final busy = _busyYears.contains(year);
    // Cursos del año (incluye los que quedaron fuera de la configuración, si los hubiera).
    final yearCourses = controller.courses.where((c) => c.yearLevel == year).toList();
    final maxDiv = [divisions, for (final c in yearCourses) int.tryParse(c.division) ?? 0].reduce((a, b) => a > b ? a : b);

    final tiles = <Widget>[];
    for (var d = 1; d <= maxDiv; d++) {
      final c = _courseFor(year, d);
      if (query.isNotEmpty && (c == null || !aamMatches(query, [c.name]))) continue;
      if (c != null) {
        tiles.add(
          _CourseTile(
            course: c,
            preceptor: controller.isAdmin ? (preceptorByCourse[c.id] ?? 'sin asignar') : null,
            outOfRange: d > divisions,
            onWorkshops: () => showWorkshopGroupsManager(context, controller, c),
            onDelete: () => _delete(c),
          ),
        );
      } else if (d <= divisions) {
        tiles.add(_MissingCourseTile(name: courseNameFor(year, d), onCreate: () => _create(year, d)));
      }
    }
    if (query.isNotEmpty && tiles.isEmpty) return const [];

    return [
      Container(
        width: double.infinity, // todos los años con el mismo ancho
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: theme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('$year.º año', style: theme.displayText(size: 22)),
                // Divisiones del año: mínimo 3, se pueden aumentar.
                Container(
                  decoration: BoxDecoration(
                    color: theme.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: theme.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Quitar una división',
                        visualDensity: VisualDensity.compact,
                        onPressed: busy || divisions <= _minDivisions ? null : () => _setDivisions(year, divisions - 1),
                        icon: const Icon(Icons.remove_rounded, size: 18),
                      ),
                      SizedBox(
                        width: 112,
                        child: busy
                            ? const Center(
                                child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                              )
                            : Text(
                                '$divisions divisiones',
                                textAlign: TextAlign.center,
                                style: theme.uiText(size: 13, weight: FontWeight.w600),
                              ),
                      ),
                      IconButton(
                        tooltip: 'Agregar una división',
                        visualDensity: VisualDensity.compact,
                        onPressed: busy || divisions >= _maxDivisions ? null : () => _setDivisions(year, divisions + 1),
                        icon: const Icon(Icons.add_rounded, size: 18),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 10, runSpacing: 10, children: tiles),
          ],
        ),
      ),
    ];
  }
}

/// Curso existente dentro de su año.
class _CourseTile extends StatelessWidget {
  const _CourseTile({
    required this.course,
    required this.preceptor,
    required this.outOfRange,
    required this.onWorkshops,
    required this.onDelete,
  });

  final Course course;
  final String? preceptor;
  final bool outOfRange;
  final VoidCallback onWorkshops;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final c = course;
    return Container(
      width: 236,
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 10),
      decoration: BoxDecoration(
        color: theme.isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: (outOfRange ? AamColors.warning : AamColors.violet).withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(c.name, style: theme.uiText(size: 15, weight: FontWeight.w700)),
              ),
              IconButton(
                tooltip: 'Talleres',
                visualDensity: VisualDensity.compact,
                onPressed: onWorkshops,
                icon: Icon(Icons.handyman_outlined, size: 18, color: theme.tint(AamColors.gold)),
              ),
              IconButton(
                tooltip: 'Eliminar curso',
                visualDensity: VisualDensity.compact,
                onPressed: onDelete,
                icon: Icon(Icons.delete_outline_rounded, size: 18, color: theme.tint(AamColors.danger)),
              ),
            ],
          ),
          Text(
            '${c.studentCount} alumnos · ${c.workshopGroupCount == 0 ? 'sin talleres' : '${c.workshopGroupCount} ${c.workshopGroupCount == 1 ? 'taller' : 'talleres'}'}',
            style: theme.uiText(size: 12, color: theme.textSec),
          ),
          if (preceptor != null)
            Text(
              'Preceptor: $preceptor',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.uiText(size: 12, color: theme.textSec),
            ),
          if (outOfRange) ...[
            const SizedBox(height: 6),
            const AamPill(label: 'Fuera de las divisiones configuradas', color: AamColors.warning),
          ],
        ],
      ),
    );
  }
}

/// División configurada que todavía no tiene curso: se crea con un toque.
class _MissingCourseTile extends StatelessWidget {
  const _MissingCourseTile({required this.name, required this.onCreate});

  final String name;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return SizedBox(
      width: 236,
      height: 74,
      child: OutlinedButton.icon(
        onPressed: onCreate,
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: theme.border, style: BorderStyle.solid),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          foregroundColor: theme.textSec,
        ),
        icon: const Icon(Icons.add_rounded, size: 18),
        label: Text(
          'Crear $name',
          style: theme.uiText(size: 13.5, weight: FontWeight.w600, color: theme.textSec),
        ),
      ),
    );
  }
}

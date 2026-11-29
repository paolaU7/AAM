import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/aam_models.dart';
import '../../state/aam_controller.dart';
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

class _StudentsTab extends StatelessWidget {
  const _StudentsTab({required this.controller});
  final AamController controller;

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

  // Importación por Excel: por ahora solo el botón y su ubicación (funcionalidad pendiente).
  void _importExcel(BuildContext context) {
    showAamSnack(context, 'La importación de alumnos desde Excel (por curso) estará disponible próximamente.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    // Lupa de la barra superior: filtra por nombre, DNI, curso, taller o pulsera.
    final students = [
      for (final s in controller.students)
        if (aamMatches(controller.searchQuery, [s.fullName, s.dni, s.courseName, s.workshopGroupName, s.nfcUid ?? ''])) s,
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
          if (students.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                controller.students.isEmpty
                    ? 'Todavía no hay alumnos cargados.'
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
                              if (s.hasCard)
                                IconButton(
                                  tooltip: 'Desvincular pulsera',
                                  onPressed: () async {
                                    try {
                                      await controller.unlinkStudentCard(s.id);
                                      if (context.mounted) showAamSnack(context, 'Pulsera desvinculada.');
                                    } catch (e) {
                                      if (context.mounted) showAamSnack(context, e.toString(), isError: true);
                                    }
                                  },
                                  icon: const Icon(Icons.link_off_rounded, size: 18, color: AamColors.warning),
                                ),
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
    7 => 'ma',
    _ => 'ta',
  };
  return '$year${yearSuffix(year)} $division${divisionSuffix(division)}';
}

class _CoursesTab extends StatelessWidget {
  const _CoursesTab({required this.controller});
  final AamController controller;

  Future<void> _openCreateCourse(BuildContext context) async {
    final theme = AamThemeController.instance;
    int year = 1;
    int division = 1;
    final existing = {for (final c in controller.courses) c.name.toLowerCase()};

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final name = courseNameFor(year, division);
          final duplicated = existing.contains(name.toLowerCase());
          return AlertDialog(
            title: const Text('Nuevo curso'),
            content: SizedBox(
              width: 390,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: year,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Año'),
                          items: [for (var i = 1; i <= 7; i++) DropdownMenuItem(value: i, child: Text('$i.º año'))],
                          onChanged: (v) => setModalState(() => year = v ?? year),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: division,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'División'),
                          items: [for (var i = 1; i <= 7; i++) DropdownMenuItem(value: i, child: Text('$i.ª división'))],
                          onChanged: (v) => setModalState(() => division = v ?? division),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text('El curso se llamará', style: theme.uiText(size: 12.5, color: theme.textSec)),
                  const SizedBox(height: 4),
                  Text(name, style: theme.displayText(size: 30)),
                  if (duplicated) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Este curso ya existe.',
                      style: theme.uiText(size: 13, color: AamColors.danger, weight: FontWeight.w600),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
              ElevatedButton(
                onPressed: duplicated
                    ? null
                    : () async {
                        try {
                          await controller.createCourse(yearLevel: year, division: division);
                          if (ctx.mounted) {
                            Navigator.pop(ctx);
                            showAamSnack(context, 'Curso $name creado.');
                          }
                        } catch (e) {
                          if (ctx.mounted) showAamSnack(ctx, e.toString(), isError: true);
                        }
                      },
                child: const Text('Crear curso'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final courses = [
      for (final c in controller.courses)
        if (aamMatches(controller.searchQuery, [c.name])) c,
    ];
    final preceptorByCourse = <String, String>{
      for (final a in controller.accounts)
        if (!a.isAdmin)
          for (final c in a.courseIds) c: a.fullName,
    };

    return AamCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AamCardHeader(
            title: 'Cursos',
            subtitle: 'Cada curso se define por año (1.º a 7.º) y división (1.ª a 7.ª).',
            actions: [
              AamPrimaryButton(label: 'Nuevo curso', icon: Icons.add_rounded, onPressed: () => _openCreateCourse(context)),
            ],
          ),
          const SizedBox(height: 14),
          if (courses.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                controller.courses.isEmpty
                    ? 'Todavía no hay cursos. Creá el primero con "Nuevo curso".'
                    : 'Ningún curso coincide con "${controller.searchQuery}".',
                style: theme.uiText(color: theme.textSec),
              ),
            ),
          for (final Course c in courses)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.border),
              ),
              child: Row(
                children: [
                  const AamIconBadge(icon: Icons.class_outlined, color: AamColors.violet, size: 40),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.name, style: theme.uiText(size: 15, weight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                          '${c.studentCount} alumnos • ${c.pairedCount} con pulsera • '
                          '${c.workshopGroupCount == 0 ? 'sin talleres' : '${c.workshopGroupCount} ${c.workshopGroupCount == 1 ? 'taller' : 'talleres'}'}'
                          '${controller.isAdmin ? ' • Preceptor: ${preceptorByCourse[c.id] ?? 'sin asignar'}' : ''}',
                          style: theme.uiText(size: 12.5, color: theme.textSec),
                        ),
                      ],
                    ),
                  ),
                  AamSecondaryButton(
                    label: 'Talleres',
                    icon: Icons.handyman_outlined,
                    color: AamColors.gold,
                    onPressed: () => showWorkshopGroupsManager(context, controller, c),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Eliminar curso',
                    onPressed: () async {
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
                        if (context.mounted) showAamSnack(context, 'Curso eliminado.');
                      } catch (e) {
                        if (context.mounted) showAamSnack(context, e.toString(), isError: true);
                      }
                    },
                    icon: const Icon(Icons.delete_outline_rounded, color: AamColors.danger, size: 18),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

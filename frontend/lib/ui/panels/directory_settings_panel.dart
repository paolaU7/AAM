import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/aam_models.dart';
import '../../state/aam_controller.dart';

class DirectorySettingsPanel extends StatefulWidget {
  const DirectorySettingsPanel({super.key, required this.controller});

  final AamController controller;

  @override
  State<DirectorySettingsPanel> createState() => _DirectorySettingsPanelState();
}

class _DirectorySettingsPanelState extends State<DirectorySettingsPanel> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(40, 8, 40, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AamSectionHeader(
            title: 'Alumnos, cursos y reglas',
            subtitle: 'Administrá el alumnado habilitado en los tótems y la tolerancia horaria institucional.',
          ),
          const SizedBox(height: 16),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Alumnos y Pulseras'), icon: Icon(Icons.people_outline_rounded)),
              ButtonSegment(value: 1, label: Text('Cursos'), icon: Icon(Icons.class_outlined)),
              ButtonSegment(value: 2, label: Text('Reglas del Sistema'), icon: Icon(Icons.settings_outlined)),
            ],
            selected: {_tab},
            onSelectionChanged: (s) => setState(() => _tab = s.first),
          ),
          const SizedBox(height: 18),
          if (_tab == 0) _StudentsTab(controller: widget.controller),
          if (_tab == 1) _CoursesTab(controller: widget.controller),
          if (_tab == 2) _SettingsTab(controller: widget.controller),
          if (widget.controller.errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(widget.controller.errorMessage!, style: theme.uiText(color: AamColors.danger)),
          ],
        ],
      ),
    );
  }
}

class _StudentsTab extends StatelessWidget {
  const _StudentsTab({required this.controller});
  final AamController controller;

  Future<void> _openCreateStudent(BuildContext context) async {
    if (controller.courses.isEmpty) {
      showAamSnack(context, 'Creá al menos un curso antes de cargar alumnos.', isError: true);
      return;
    }
    final firstCtrl = TextEditingController();
    final lastCtrl = TextEditingController();
    final dniCtrl = TextEditingController();
    String courseId = controller.courses.first.id;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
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
      ),
    );
    firstCtrl.dispose();
    lastCtrl.dispose();
    dniCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final students = controller.students;

    return AamCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Padrón de Alumnos (${students.length})', style: theme.uiText(size: 16, weight: FontWeight.w800)),
              const Spacer(),
              AamPrimaryButton(
                label: 'Agregar Alumno',
                icon: Icons.person_add_alt_1_rounded,
                onPressed: () => _openCreateStudent(context),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Alumno')),
                DataColumn(label: Text('DNI')),
                DataColumn(label: Text('Curso')),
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
                                  await controller.unlinkStudentCard(s.id);
                                  if (context.mounted) showAamSnack(context, 'Pulsera desvinculada.');
                                },
                                icon: const Icon(Icons.link_off_rounded, size: 18, color: AamColors.warning),
                              ),
                            IconButton(
                              tooltip: 'Eliminar alumno',
                              onPressed: () async {
                                await controller.deleteStudent(s.id);
                                if (context.mounted) showAamSnack(context, 'Alumno eliminado.');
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

class _CoursesTab extends StatelessWidget {
  const _CoursesTab({required this.controller});
  final AamController controller;

  Future<void> _openCreateCourse(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final startCtrl = TextEditingController(text: '07:30');
    final tolCtrl = TextEditingController(text: '15');
    String shift = 'morning';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Nuevo curso'),
          content: SizedBox(
            width: 390,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nombre (ej. 5° 1° Mecatrónica)'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: shift,
                  decoration: const InputDecoration(labelText: 'Turno'),
                  items: const [
                    DropdownMenuItem(value: 'morning', child: Text('Mañana')),
                    DropdownMenuItem(value: 'afternoon', child: Text('Tarde')),
                    DropdownMenuItem(value: 'evening', child: Text('Vespertino')),
                  ],
                  onChanged: (v) => setModalState(() => shift = v ?? shift),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: startCtrl,
                  decoration: const InputDecoration(labelText: 'Horario de ingreso (HH:MM)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: tolCtrl,
                  decoration: const InputDecoration(labelText: 'Tolerancia tardanza (min)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await controller.createCourse(
                    name: nameCtrl.text.trim(),
                    shift: shift,
                    yearLevel: 1,
                    division: '1',
                    startTime: startCtrl.text.trim(),
                    lateToleranceMinutes: int.tryParse(tolCtrl.text.trim()) ?? 15,
                  );
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    showAamSnack(context, 'Curso creado.');
                  }
                } catch (e) {
                  if (ctx.mounted) showAamSnack(ctx, e.toString(), isError: true);
                }
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    startCtrl.dispose();
    tolCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return AamCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Cursos Activos', style: theme.uiText(size: 16, weight: FontWeight.w800)),
              const Spacer(),
              AamPrimaryButton(label: 'Nuevo Curso', icon: Icons.add_rounded, onPressed: () => _openCreateCourse(context)),
            ],
          ),
          const SizedBox(height: 14),
          for (final c in controller.courses)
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.name, style: theme.uiText(size: 14.5, weight: FontWeight.w700)),
                        Text(
                          'Ingreso ${c.startTime} • Tolerancia ${c.lateToleranceMinutes} min • ${c.pairedCount}/${c.studentCount} pulseras vinculadas',
                          style: theme.uiText(size: 12, color: theme.textSec),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Eliminar curso',
                    onPressed: () async {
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

class _SettingsTab extends StatefulWidget {
  const _SettingsTab({required this.controller});
  final AamController controller;

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  late final _nameCtrl = TextEditingController(text: widget.controller.settings?.institutionName ?? 'Escuela Técnica AAM');
  late final _startCtrl = TextEditingController(text: widget.controller.settings?.defaultStartTime ?? '07:30');
  late final _lateCtrl = TextEditingController(text: '${widget.controller.settings?.lateToleranceMinutes ?? 15}');
  late final _absCtrl = TextEditingController(text: '${widget.controller.settings?.absentAfterMinutes ?? 60}');
  late final _pairCtrl = TextEditingController(text: '${widget.controller.settings?.pairingTimeoutSeconds ?? 600}');
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _startCtrl.dispose();
    _lateCtrl.dispose();
    _absCtrl.dispose();
    _pairCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.controller.saveSettings(
        SchoolSettings(
          institutionName: _nameCtrl.text.trim(),
          defaultStartTime: _startCtrl.text.trim(),
          lateToleranceMinutes: int.tryParse(_lateCtrl.text.trim()) ?? 15,
          absentAfterMinutes: int.tryParse(_absCtrl.text.trim()) ?? 60,
          pairingTimeoutSeconds: int.tryParse(_pairCtrl.text.trim()) ?? 600,
        ),
      );
      if (mounted) showAamSnack(context, 'Configuración guardada.');
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return AamCard(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Parámetros Generales AAM', style: theme.uiText(size: 16, weight: FontWeight.w800)),
            const SizedBox(height: 14),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Nombre institucional'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _startCtrl,
              decoration: const InputDecoration(labelText: 'Horario por defecto (HH:MM)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _lateCtrl,
              decoration: const InputDecoration(labelText: 'Tolerancia tarde (minutos)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _absCtrl,
              decoration: const InputDecoration(labelText: 'Ausente con presencia luego de (minutos)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pairCtrl,
              decoration: const InputDecoration(labelText: 'Timeout de modo vinculación (segundos)'),
            ),
            const SizedBox(height: 18),
            Align(
              alignment: Alignment.centerLeft,
              child: AamPrimaryButton(label: 'Guardar Reglas', icon: Icons.save_rounded, loading: _saving, onPressed: _save),
            ),
          ],
        ),
      ),
    );
  }
}

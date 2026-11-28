import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/aam_models.dart';
import '../../state/aam_controller.dart';

/// Abre la gestión de grupos de taller de un curso.
/// En pantallas chicas ocupa toda la pantalla (mobile-first).
Future<void> showWorkshopGroupsManager(BuildContext context, AamController controller, Course course) {
  final narrow = MediaQuery.sizeOf(context).width < 640;
  final content = _WorkshopGroupsManager(controller: controller, course: course);
  if (narrow) {
    return Navigator.of(context).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => content));
  }
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680, maxHeight: 760), child: content),
    ),
  );
}

class _WorkshopGroupsManager extends StatefulWidget {
  const _WorkshopGroupsManager({required this.controller, required this.course});

  final AamController controller;
  final Course course;

  @override
  State<_WorkshopGroupsManager> createState() => _WorkshopGroupsManagerState();
}

/// Filtro de la lista de alumnos: todos, sin taller, o un grupo puntual (id).
const _filterAll = '__all__';
const _filterNone = '__none__';

class _WorkshopGroupsManagerState extends State<_WorkshopGroupsManager> {
  bool _loading = true;
  bool _busy = false;
  String _filter = _filterAll;
  final Set<String> _savingStudents = {};

  AamController get _c => widget.controller;
  List<WorkshopGroup> get _groups => _c.workshopGroups[widget.course.id] ?? const [];
  List<Student> get _students => _c.students.where((s) => s.courseId == widget.course.id).toList();

  @override
  void initState() {
    super.initState();
    _c.addListener(_onChange);
    _load();
  }

  @override
  void dispose() {
    _c.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    try {
      await _c.loadWorkshopGroups(widget.course.id);
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String get _nextName => 'Taller ${String.fromCharCode('A'.codeUnitAt(0) + _groups.length)}';

  Future<void> _addGroup() async {
    setState(() => _busy = true);
    try {
      await _c.createWorkshopGroup(widget.course.id);
      if (mounted) showAamSnack(context, 'Grupo agregado.');
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteLast() async {
    final last = _groups.last;
    final ok = await showAamConfirm(
      context,
      title: 'Eliminar ${last.name}',
      message: last.studentCount > 0
          ? '${last.name} tiene ${last.studentCount} alumno(s). Si lo eliminás, esos alumnos quedan sin taller.'
          : '¿Eliminar ${last.name}?',
      confirmLabel: 'Eliminar',
      danger: true,
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await _c.deleteWorkshopGroup(widget.course.id, last.id);
      if (_filter == last.id) _filter = _filterAll;
      if (mounted) showAamSnack(context, '${last.name} eliminado.');
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _assign(Student s, String? groupId) async {
    if (groupId == s.workshopGroupId) return;
    setState(() => _savingStudents.add(s.id));
    try {
      await _c.setStudentWorkshopGroup(s, groupId);
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _savingStudents.remove(s.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final groups = _groups;
    final students = _students;
    final visible = switch (_filter) {
      _filterAll => students,
      _filterNone => students.where((s) => !s.hasWorkshopGroup).toList(),
      _ => students.where((s) => s.workshopGroupId == _filter).toList(),
    };
    final withoutGroup = students.where((s) => !s.hasWorkshopGroup).length;

    return Scaffold(
      backgroundColor: AamColors.dialogBg,
      appBar: AppBar(
        backgroundColor: AamColors.dialogBg,
        surfaceTintColor: Colors.transparent,
        title: Text('Talleres de ${widget.course.name}', style: theme.displayText(size: 24)),
        actions: [
          IconButton(tooltip: 'Cerrar', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded)),
        ],
        automaticallyImplyLeading: false,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: [
                // --- Grupos ---
                Text('Grupos', style: theme.uiText(size: 15, weight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  'Los grupos se nombran solos con letras consecutivas. Cada alumno puede estar en un solo grupo, o en ninguno.',
                  style: theme.uiText(size: 12.5, color: theme.textSec, height: 1.4),
                ),
                const SizedBox(height: 12),
                if (groups.isEmpty)
                  Text('Este curso todavía no tiene grupos de taller.', style: theme.uiText(color: theme.textSec))
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final g in groups)
                        AamPill(label: '${g.name} · ${g.studentCount}', color: AamColors.gold, icon: Icons.handyman_outlined),
                    ],
                  ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    AamPrimaryButton(
                      label: 'Agregar $_nextName',
                      icon: Icons.add_rounded,
                      loading: _busy,
                      onPressed: groups.length >= 26 ? null : _addGroup,
                    ),
                    if (groups.isNotEmpty)
                      AamSecondaryButton(
                        label: 'Eliminar ${groups.last.name}',
                        icon: Icons.delete_outline_rounded,
                        color: AamColors.danger,
                        onPressed: _busy ? null : _deleteLast,
                      ),
                  ],
                ),
                const SizedBox(height: 26),

                // --- Alumnos ---
                Text('Alumnos del curso (${students.length})', style: theme.uiText(size: 15, weight: FontWeight.w700)),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterChip(
                        label: 'Todos',
                        selected: _filter == _filterAll,
                        onTap: () => setState(() => _filter = _filterAll),
                      ),
                      for (final g in groups)
                        _FilterChip(
                          label: '${g.name} (${g.studentCount})',
                          selected: _filter == g.id,
                          onTap: () => setState(() => _filter = g.id),
                        ),
                      _FilterChip(
                        label: 'Sin taller ($withoutGroup)',
                        selected: _filter == _filterNone,
                        onTap: () => setState(() => _filter = _filterNone),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (students.isEmpty)
                  Text('Este curso no tiene alumnos.', style: theme.uiText(color: theme.textSec))
                else if (visible.isEmpty)
                  Text('No hay alumnos en este filtro.', style: theme.uiText(color: theme.textSec))
                else
                  for (final s in visible)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                                Text(s.fullName, style: theme.uiText(size: 14, weight: FontWeight.w600)),
                                Text('DNI ${s.dni}', style: theme.monoText(size: 11.5, color: theme.textSec)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          if (_savingStudents.contains(s.id))
                            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          else
                            SizedBox(
                              width: 150,
                              child: DropdownButtonFormField<String>(
                                initialValue: s.workshopGroupId ?? '',
                                isExpanded: true,
                                isDense: true,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                ),
                                items: [
                                  const DropdownMenuItem(value: '', child: Text('Sin taller')),
                                  for (final g in groups) DropdownMenuItem(value: g.id, child: Text(g.name)),
                                ],
                                onChanged: groups.isEmpty ? null : (v) => _assign(s, (v == null || v.isEmpty) ? null : v),
                              ),
                            ),
                        ],
                      ),
                    ),
              ],
            ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(label: Text(label), selected: selected, onSelected: (_) => onTap()),
    );
  }
}

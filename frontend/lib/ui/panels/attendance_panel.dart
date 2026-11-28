import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/aam_models.dart';
import '../../data/services/download_helper.dart';
import '../../state/aam_controller.dart';

class AttendancePanel extends StatefulWidget {
  const AttendancePanel({super.key, required this.controller});

  final AamController controller;

  @override
  State<AttendancePanel> createState() => _AttendancePanelState();
}

class _AttendancePanelState extends State<AttendancePanel> {
  String _date = DateFormat('yyyy-MM-dd').format(DateTime.now());
  late final TextEditingController _dateCtrl = TextEditingController(text: _date);
  String _courseId = '';
  String _source = '';
  String _status = '';
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _dateCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _applyFilter() async {
    _date = _dateCtrl.text.trim();
    await widget.controller.refreshAttendanceOnly(
      date: _date,
      courseId: _courseId,
      source: _source,
      status: _status,
      query: _searchCtrl.text.trim(),
    );
  }

  Future<void> _exportCsv() async {
    try {
      final csv = await widget.controller.api.downloadAttendanceCsv(
        date: _date,
        courseId: _courseId,
        source: _source,
        status: _status,
        query: _searchCtrl.text.trim(),
      );
      triggerCsvDownload('aam_asistencia_$_date.csv', csv);
      if (mounted) showAamSnack(context, 'Archivo CSV generado.');
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> _openManualModal() async {
    final students = widget.controller.students;
    if (students.isEmpty) return;
    String studentId = students.first.id;
    String status = 'present';
    final noteCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Registrar asistencia manual'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: studentId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Alumno'),
                  items: [
                    for (final s in students) DropdownMenuItem(value: s.id, child: Text('${s.fullName} (${s.courseName})')),
                  ],
                  onChanged: (v) => setModalState(() => studentId = v ?? studentId),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Estado'),
                  items: const [
                    DropdownMenuItem(value: 'present', child: Text('Presente')),
                    DropdownMenuItem(value: 'late', child: Text('Tarde')),
                    DropdownMenuItem(value: 'absent_with_presence', child: Text('Ausente c/ presencia')),
                    DropdownMenuItem(value: 'absent', child: Text('Ausente')),
                  ],
                  onChanged: (v) => setModalState(() => status = v ?? status),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'Observación (opcional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await widget.controller.recordManualAttendance(
                    studentId: studentId,
                    status: status,
                    note: noteCtrl.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) showAamSnack(context, 'Asistencia guardada.');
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
    noteCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final items = widget.controller.attendance;
    final timeFmt = DateFormat('HH:mm:ss');

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(40, 8, 40, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AamSectionHeader(
            title: 'Monitor de asistencia',
            subtitle: 'Lecturas provenientes de tótems NFC, teclado DNI y carga manual.',
            trailing: Wrap(
              spacing: 10,
              children: [
                AamSecondaryButton(label: 'Exportar CSV', icon: Icons.download_rounded, onPressed: _exportCsv),
                AamPrimaryButton(label: 'Carga Manual', icon: Icons.edit_calendar_rounded, onPressed: _openManualModal),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AamCard(
            padding: const EdgeInsets.all(14),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 170,
                  child: TextField(
                    controller: _dateCtrl,
                    decoration: const InputDecoration(labelText: 'Fecha (YYYY-MM-DD)', isDense: true),
                    onSubmitted: (_) => _applyFilter(),
                  ),
                ),
                SizedBox(
                  width: 200,
                  child: DropdownButtonFormField<String>(
                    initialValue: _courseId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Curso', isDense: true),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('Todos')),
                      for (final c in widget.controller.courses) DropdownMenuItem(value: c.id, child: Text(c.name)),
                    ],
                    onChanged: (v) {
                      _courseId = v ?? '';
                      _applyFilter();
                    },
                  ),
                ),
                SizedBox(
                  width: 170,
                  child: DropdownButtonFormField<String>(
                    initialValue: _source,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Fuente', isDense: true),
                    items: const [
                      DropdownMenuItem(
                        value: '',
                        child: Text('Todas', overflow: TextOverflow.ellipsis),
                      ),
                      DropdownMenuItem(
                        value: 'nfc',
                        child: Text('NFC', overflow: TextOverflow.ellipsis),
                      ),
                      DropdownMenuItem(
                        value: 'dni',
                        child: Text('DNI', overflow: TextOverflow.ellipsis),
                      ),
                      DropdownMenuItem(
                        value: 'manual',
                        child: Text('Manual', overflow: TextOverflow.ellipsis),
                      ),
                    ],
                    onChanged: (v) {
                      _source = v ?? '';
                      _applyFilter();
                    },
                  ),
                ),
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<String>(
                    initialValue: _status,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Estado', isDense: true),
                    items: const [
                      DropdownMenuItem(
                        value: '',
                        child: Text('Todos', overflow: TextOverflow.ellipsis),
                      ),
                      DropdownMenuItem(
                        value: 'present',
                        child: Text('Presente', overflow: TextOverflow.ellipsis),
                      ),
                      DropdownMenuItem(
                        value: 'late',
                        child: Text('Tarde', overflow: TextOverflow.ellipsis),
                      ),
                      DropdownMenuItem(
                        value: 'absent_with_presence',
                        child: Text('Ausente c/ pres.', overflow: TextOverflow.ellipsis),
                      ),
                      DropdownMenuItem(
                        value: 'absent',
                        child: Text('Ausente', overflow: TextOverflow.ellipsis),
                      ),
                    ],
                    onChanged: (v) {
                      _status = v ?? '';
                      _applyFilter();
                    },
                  ),
                ),
                SizedBox(
                  width: 210,
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Buscar alumno o DNI',
                      prefixIcon: Icon(Icons.search_rounded, size: 18),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _applyFilter(),
                  ),
                ),
                AamSecondaryButton(label: 'Filtrar', icon: Icons.filter_list_rounded, onPressed: _applyFilter),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AamCard(
            padding: EdgeInsets.zero,
            child: items.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(28),
                    child: Center(
                      child: Text(
                        'No hay registros de asistencia para los filtros seleccionados.',
                        style: theme.uiText(color: theme.textSec),
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('Hora')),
                        DataColumn(label: Text('Alumno')),
                        DataColumn(label: Text('DNI')),
                        DataColumn(label: Text('Curso')),
                        DataColumn(label: Text('Tótem')),
                        DataColumn(label: Text('Fuente')),
                        DataColumn(label: Text('Estado')),
                        DataColumn(label: Text('Corregir')),
                      ],
                      rows: [
                        for (final AttendanceItem item in items)
                          DataRow(
                            cells: [
                              DataCell(Text(timeFmt.format(item.entryTimestamp.toLocal()), style: theme.monoText(size: 12))),
                              DataCell(Text(item.studentName, style: theme.uiText(weight: FontWeight.w700))),
                              DataCell(Text(item.studentDni, style: theme.monoText(size: 12))),
                              DataCell(Text(item.courseName)),
                              DataCell(Text(item.totemName)),
                              DataCell(AamPill(label: formatSourceLabel(item.source), color: AamColors.info, mono: true)),
                              DataCell(AamPill(label: formatStatusLabel(item.status), color: statusColor(item.status))),
                              DataCell(
                                PopupMenuButton<String>(
                                  tooltip: 'Cambiar estado',
                                  icon: const Icon(Icons.edit_outlined, size: 18),
                                  onSelected: (next) async {
                                    try {
                                      await widget.controller.updateAttendanceStatus(item.id, next);
                                      if (context.mounted) showAamSnack(context, 'Estado actualizado.');
                                    } catch (e) {
                                      if (context.mounted) showAamSnack(context, e.toString(), isError: true);
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(value: 'present', child: Text('Presente')),
                                    PopupMenuItem(value: 'late', child: Text('Tarde')),
                                    PopupMenuItem(value: 'absent_with_presence', child: Text('Ausente c/ presencia')),
                                    PopupMenuItem(value: 'absent', child: Text('Ausente')),
                                  ],
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

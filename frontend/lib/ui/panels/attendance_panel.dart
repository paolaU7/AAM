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

  Future<void> _exportXlsx() async {
    try {
      final bytes = await widget.controller.api.downloadAttendanceXlsx(
        date: _date,
        courseId: _courseId,
        source: _source,
        status: _status,
        query: _searchCtrl.text.trim(),
      );
      final name = _date.isEmpty ? 'AAM - Asistencia.xlsx' : 'AAM - Asistencia $_date.xlsx';
      triggerFileDownload(name, bytes);
      if (mounted) showAamSnack(context, 'Planilla Excel descargada: $name');
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    }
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
            subtitle:
                'Consultá la asistencia registrada por los tótems y por los preceptores. '
                'Esta sección es solo de consulta: la carga de asistencia se hace desde el panel de preceptores.',
            trailing: AamSecondaryButton(label: 'Exportar Excel', icon: Icons.download_rounded, onPressed: _exportXlsx),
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
                      DropdownMenuItem(
                        value: 'qr',
                        child: Text('QR', overflow: TextOverflow.ellipsis),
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
                      DropdownMenuItem(
                        value: 'non_computable_absence',
                        child: Text('No computable', overflow: TextOverflow.ellipsis),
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
                : AamFullWidthTable(
                    table: DataTable(
                      columns: const [
                        DataColumn(label: Text('Hora')),
                        DataColumn(label: Text('Alumno')),
                        DataColumn(label: Text('DNI')),
                        DataColumn(label: Text('Curso')),
                        DataColumn(label: Text('Tótem')),
                        DataColumn(label: Text('Fuente')),
                        DataColumn(label: Text('Estado')),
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

import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/preceptor_models.dart';
import '../../data/services/aam_api_client.dart';
import 'prec_common.dart';
import 'student_profile_page.dart';

/// Asistencia del día de un curso. Muestra lo que registraron los tótems y permite
/// corregir el estado de cualquier alumno con un toque.
class CourseAttendancePage extends StatefulWidget {
  const CourseAttendancePage({super.key, required this.api, required this.courseId, required this.courseName, this.date});

  final AamApiClient api;
  final String courseId;
  final String courseName;
  final String? date;

  @override
  State<CourseAttendancePage> createState() => _CourseAttendancePageState();
}

class _CourseAttendancePageState extends State<CourseAttendancePage> {
  DayAttendance? _day;
  String? _error;
  String _filter = 'all';
  late String _date = widget.date ?? ymd(DateTime.now());
  final Set<String> _saving = {};
  Timer? _autoRefresh;

  bool get _isToday => _date == ymd(DateTime.now());

  @override
  void initState() {
    super.initState();
    _load();
    // Los ingresos del tótem llegan durante la mañana: se actualiza solo.
    _autoRefresh = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_isToday && _saving.isEmpty) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _autoRefresh?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final day = await widget.api.precDayAttendance(widget.courseId, date: _date);
      if (mounted) {
        setState(() {
          _day = day;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && !silent) setState(() => _error = e.toString());
    }
  }

  void _changeDate(int deltaDays) {
    final next = parseYmd(_date).add(Duration(days: deltaDays));
    if (next.isAfter(DateTime.now())) return;
    setState(() {
      _date = ymd(next);
      _day = null;
    });
    _load();
  }

  Future<void> _setStatus(DayAttendanceRow row, String status) async {
    if (row.hasRecord && row.status == status) return;
    setState(() => _saving.add(row.studentId));
    try {
      final updated = await widget.api.precSetAttendance(widget.courseId, row.studentId, status, date: _date);
      if (mounted) setState(() => _day = _day?.withRow(updated));
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving.remove(row.studentId));
    }
  }

  Future<void> _openStatusSheet(DayAttendanceRow row) async {
    final theme = AamThemeController.instance;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AamThemeController.instance.dialogBg,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${row.firstName} ${row.lastName}', style: theme.displayText(size: 26)),
              const SizedBox(height: 4),
              Text(_originText(row), style: theme.uiText(size: 13, color: theme.textSec)),
              const SizedBox(height: 18),
              for (final s in AttStatus.all) ...[
                _StatusOption(
                  status: s,
                  selected: row.hasRecord && row.simpleStatus == s.value,
                  onTap: () {
                    Navigator.pop(ctx);
                    _setStatus(row, s.value);
                  },
                ),
                const SizedBox(height: 10),
              ],
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => StudentProfilePage(api: widget.api, studentId: row.studentId),
                    ),
                  );
                },
                icon: const Icon(Icons.person_outline_rounded),
                label: const Text('Ver ficha del alumno'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _originText(DayAttendanceRow r) {
    if (!r.hasRecord) return 'Sin ingreso registrado';
    final time = r.entryTimestamp != null ? hhmm(r.entryTimestamp!) : '';
    final origin = switch (r.source) {
      'nfc' => 'Tótem (pulsera) $time',
      'dni' => 'Tótem (DNI) $time',
      'qr' => 'QR $time',
      _ => 'Carga manual',
    };
    if (r.automatic) return origin;
    if (r.source == 'manual') return r.modifiedBy.isEmpty ? origin : 'Cargado por ${r.modifiedBy}';
    return '$origin · corregido por ${r.modifiedBy.isEmpty ? 'preceptor' : r.modifiedBy}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final day = _day;
    final rows = day == null
        ? const <DayAttendanceRow>[]
        : day.rows.where((r) => _filter == 'all' || r.simpleStatus == _filter).toList();

    return AamBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          title: Text(widget.courseName, style: theme.displayText(size: 26)),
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
                    // Fecha con flechas para revisar días anteriores.
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Día anterior',
                          onPressed: () => _changeDate(-1),
                          icon: const Icon(Icons.chevron_left_rounded, size: 28),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Text(capitalize(longDate(_date)), style: theme.uiText(size: 16, weight: FontWeight.w700)),
                              Text(_isToday ? 'Hoy' : 'Día anterior', style: theme.uiText(size: 12, color: theme.textSec)),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Día siguiente',
                          onPressed: _isToday ? null : () => _changeDate(1),
                          icon: const Icon(Icons.chevron_right_rounded, size: 28),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_error != null && day == null)
                      PrecEmpty(
                        icon: Icons.wifi_off_rounded,
                        title: 'No se pudo cargar la asistencia',
                        message: _error,
                        action: OutlinedButton(onPressed: _load, child: const Text('Reintentar')),
                      )
                    else if (day == null)
                      const Padding(
                        padding: EdgeInsets.all(48),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else ...[
                      StatRow(
                        children: [
                          StatTile(
                            label: 'Presentes',
                            value: day.present,
                            color: AamColors.success,
                            selected: _filter == 'present',
                            onTap: () => setState(() => _filter = _filter == 'present' ? 'all' : 'present'),
                          ),
                          StatTile(
                            label: 'Tarde',
                            value: day.late,
                            color: AamColors.warning,
                            selected: _filter == 'late',
                            onTap: () => setState(() => _filter = _filter == 'late' ? 'all' : 'late'),
                          ),
                          StatTile(
                            label: 'Ausentes',
                            value: day.absent,
                            color: AamColors.danger,
                            selected: _filter == 'absent',
                            onTap: () => setState(() => _filter = _filter == 'absent' ? 'all' : 'absent'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Text(
                            _filter == 'all'
                                ? 'Todos los alumnos (${day.total})'
                                : '${AttStatus.of(_filter).label} (${rows.length})',
                            style: theme.uiText(size: 14, weight: FontWeight.w700),
                          ),
                          const Spacer(),
                          if (_filter != 'all')
                            TextButton(onPressed: () => setState(() => _filter = 'all'), child: const Text('Ver todos')),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('Tocá un alumno para cambiar su estado.', style: theme.uiText(size: 12.5, color: theme.textSec)),
                      const SizedBox(height: 10),
                      if (day.rows.isEmpty)
                        const PrecEmpty(icon: Icons.people_outline_rounded, title: 'Este curso no tiene alumnos cargados')
                      else if (rows.isEmpty)
                        PrecEmpty(
                          icon: Icons.filter_alt_off_outlined,
                          title: 'No hay alumnos en "${AttStatus.of(_filter).label}"',
                        )
                      else
                        for (final r in rows)
                          _StudentRow(
                            row: r,
                            origin: _originText(r),
                            saving: _saving.contains(r.studentId),
                            onTap: () => _openStatusSheet(r),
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

class _StudentRow extends StatelessWidget {
  const _StudentRow({required this.row, required this.origin, required this.saving, required this.onTap});

  final DayAttendanceRow row;
  final String origin;
  final bool saving;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final s = AttStatus.of(row.status);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AamThemeController.instance.row,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: s.color.withValues(alpha: row.hasRecord ? 0.45 : 0.2)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: saving ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                // Barra de color: el estado se reconoce de un vistazo.
                Container(
                  width: 5,
                  height: 40,
                  decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(4)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${row.lastName}, ${row.firstName}', style: theme.uiText(size: 15, weight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(
                            row.automatic
                                ? Icons.sensors_rounded
                                : (row.hasRecord ? Icons.edit_note_rounded : Icons.remove_circle_outline_rounded),
                            size: 14,
                            color: theme.textSec,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              origin,
                              style: theme.uiText(size: 12, color: theme.textSec),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      if (row.earlyDepartureAt != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'Se retiró a las ${hhmm(row.earlyDepartureAt!)}',
                            style: theme.uiText(size: 12, color: AamColors.info),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (saving)
                  const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                else
                  StatusChip(status: row.status),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusOption extends StatelessWidget {
  const _StatusOption({required this.status, required this.selected, required this.onTap});

  final AttStatus status;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Material(
      color: status.color.withValues(alpha: selected ? 0.28 : 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: status.color.withValues(alpha: selected ? 1 : 0.45),
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              const SizedBox(width: 18),
              Icon(status.icon, color: status.color, size: 26),
              const SizedBox(width: 14),
              Text(status.label, style: theme.uiText(size: 17, weight: FontWeight.w700)),
              const Spacer(),
              if (selected) Text('Actual', style: theme.uiText(size: 12.5, color: theme.textSec)),
              const SizedBox(width: 18),
            ],
          ),
        ),
      ),
    );
  }
}

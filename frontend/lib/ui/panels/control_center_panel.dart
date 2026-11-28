import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/aam_models.dart';
import '../../state/aam_controller.dart';

class ControlCenterPanel extends StatelessWidget {
  const ControlCenterPanel({super.key, required this.controller});

  final AamController controller;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final sum = controller.summary;
    final totems = controller.totems;

    if (sum == null && controller.loadingData) {
      return const Center(child: CircularProgressIndicator());
    }

    final totalStudents = sum?.totalStudents ?? controller.students.length;
    final pairedStudents = sum?.pairedStudents ?? controller.students.where((s) => s.hasCard).length;
    final present = sum?.presentCount ?? 0;
    final late = sum?.lateCount ?? 0;
    final onlineTotems = totems.where((t) => t.online).length;
    final pairingTotems = totems.where((t) => t.isPairing).length;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(40, 8, 40, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AamSectionHeader(
            title: 'Hola, ${_greetingName(controller.currentUser?.fullName)}.',
            subtitle: 'Acá podés seguir en vivo los tótems, las pulseras NFC y los ingresos del día ${sum?.date ?? ''}.',
            trailing: AamPrimaryButton(
              label: 'Abrir Vinculación',
              icon: Icons.nfc_rounded,
              onPressed: () => controller.setSection(AamNavSection.pairingWorkbench),
            ),
          ),
          const SizedBox(height: 36),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 980 ? 3 : (constraints.maxWidth >= 620 ? 2 : 1);
              const gap = 28.0;
              final tiles = [
                AamKpiCard(
                  label: 'Tótems activos',
                  value: '$onlineTotems/${totems.length}',
                  subtitle: pairingTotems > 0 ? '$pairingTotems en modo vinculación.' : 'Todos en modo asistencia.',
                  icon: Icons.sensors_rounded,
                  color: AamColors.sky,
                  onTap: () => controller.setSection(AamNavSection.totems),
                ),
                AamKpiCard(
                  label: 'Pulseras vinculadas',
                  value: '$pairedStudents/$totalStudents',
                  subtitle: '${totalStudents - pairedStudents} alumnos pendientes de pulsera NFC.',
                  icon: Icons.watch_outlined,
                  color: AamColors.teal,
                  onTap: () => controller.setSection(AamNavSection.pairingWorkbench),
                ),
                AamKpiCard(
                  label: 'Presentes hoy',
                  value: '$present',
                  subtitle: 'Ingresos registrados dentro del horario.',
                  icon: Icons.person_outline_rounded,
                  color: AamColors.pink,
                  onTap: () => controller.setSection(AamNavSection.attendance),
                ),
                AamKpiCard(
                  label: 'Tardanzas hoy',
                  value: '$late',
                  subtitle: 'Ingresos fuera de la tolerancia del curso.',
                  icon: Icons.schedule_rounded,
                  color: AamColors.gold,
                  onTap: () => controller.setSection(AamNavSection.attendance),
                ),
                AamKpiCard(
                  label: 'Ausentes hoy',
                  value: '${sum?.absentCount ?? 0}',
                  subtitle: 'Alumnos sin ingreso registrado en la fecha.',
                  icon: Icons.description_outlined,
                  color: AamColors.violet,
                  onTap: () => controller.setSection(AamNavSection.attendance),
                ),
                AamKpiCard(
                  label: 'Actividad NFC',
                  value: '${totems.fold<int>(0, (a, t) => a + t.todayScans)}',
                  subtitle: 'Lecturas por ESP32 hoy. Detectá anomalías de sincronización.',
                  icon: Icons.wifi_rounded,
                  color: AamColors.info,
                  onTap: () => controller.setSection(AamNavSection.totems),
                ),
              ];
              // Filas de altura pareja, como en el diseño.
              return Column(
                children: [
                  for (var i = 0; i < tiles.length; i += cols) ...[
                    if (i > 0) const SizedBox(height: gap),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var j = i; j < i + cols; j++) ...[
                            if (j > i) const SizedBox(width: gap),
                            Expanded(child: j < tiles.length ? tiles[j] : const SizedBox()),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 28),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoCols = constraints.maxWidth >= 960;
              final fleet = _TotemsFleetCard(controller: controller, totems: totems);
              final feed = _LiveFeedCard(records: sum?.recentRecords ?? controller.attendance);

              if (!twoCols) {
                return Column(children: [fleet, const SizedBox(height: 16), feed]);
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: fleet),
                  const SizedBox(width: 16),
                  Expanded(flex: 6, child: feed),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          if (sum != null && sum.courseBreakdown.isNotEmpty) ...[
            AamCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Presentismo por curso', style: theme.displayText(size: 24)),
                  const SizedBox(height: 14),
                  for (final stat in sum.courseBreakdown) ...[_CourseBar(stat: stat), const SizedBox(height: 10)],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TotemsFleetCard extends StatelessWidget {
  const _TotemsFleetCard({required this.controller, required this.totems});
  final AamController controller;
  final List<Totem> totems;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return AamCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Flota de tótems ESP32', style: theme.displayText(size: 24), overflow: TextOverflow.ellipsis),
              ),
              TextButton(onPressed: () => controller.setSection(AamNavSection.totems), child: const Text('Administrar')),
            ],
          ),
          const SizedBox(height: 10),
          if (totems.isEmpty)
            Text('No hay tótems registrados todavía.', style: theme.uiText(color: theme.textSec))
          else
            for (final t in totems)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: t.isPairing ? AamColors.cyan.withValues(alpha: 0.6) : theme.border),
                ),
                child: Row(
                  children: [
                    AamLiveDot(active: t.online, color: t.online ? AamColors.success : theme.textSec),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.name, style: theme.uiText(size: 14, weight: FontWeight.w700)),
                          Text(
                            '${t.location} • ${t.todayScans} lecturas hoy',
                            style: theme.uiText(size: 12, color: theme.textSec),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    AamPill(
                      label: t.isPairing ? 'Vinculación ${t.formattedTimer}' : 'Asistencia',
                      color: t.isPairing ? AamColors.cyan : AamColors.primaryLight,
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Abrir estación en Web de Vinculación',
                      onPressed: () => controller.setSection(AamNavSection.pairingWorkbench),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _LiveFeedCard extends StatelessWidget {
  const _LiveFeedCard({required this.records});
  final List<AttendanceItem> records;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final fmt = DateFormat('HH:mm:ss');

    return AamCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Últimos ingresos en vivo', style: theme.displayText(size: 24), overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 8),
              const AamPill(label: 'Tiempo real', color: AamColors.success, icon: Icons.sensors_rounded),
            ],
          ),
          const SizedBox(height: 12),
          if (records.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text('Sin ingresos registrados en la fecha.', style: theme.uiText(color: theme.textSec)),
            )
          else
            for (final r in records.take(8))
              Container(
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
                ),
                child: Row(
                  children: [
                    Text(fmt.format(r.entryTimestamp.toLocal()), style: theme.monoText(size: 12, color: theme.textSec)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.studentName, style: theme.uiText(size: 13.5, weight: FontWeight.w700)),
                          Text('${r.courseName} • ${r.totemName}', style: theme.uiText(size: 11.5, color: theme.textSec)),
                        ],
                      ),
                    ),
                    AamPill(label: formatSourceLabel(r.source), color: AamColors.info, mono: true),
                    const SizedBox(width: 8),
                    AamPill(label: formatStatusLabel(r.status), color: statusColor(r.status)),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _CourseBar extends StatelessWidget {
  const _CourseBar({required this.stat});
  final CourseStat stat;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final total = stat.total <= 0 ? 1 : stat.total;
    final pct = ((stat.present + stat.late) / total).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(stat.courseName, style: theme.uiText(size: 13, weight: FontWeight.w700)),
            ),
            Text(
              '${stat.present} pres. • ${stat.late} tarde / ${stat.total} alumnos',
              style: theme.monoText(size: 11.5, color: theme.textSec),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(value: pct, minHeight: 8, backgroundColor: theme.surface, color: AamColors.primaryLight),
        ),
      ],
    );
  }
}

String _greetingName(String? fullName) {
  final first = (fullName ?? '').trim().split(RegExp(r'\s+')).first;
  return first.isEmpty ? 'equipo' : first;
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/aam_models.dart';
import '../../data/services/aam_api_client.dart';
import '../../state/aam_controller.dart';

class PairingWorkbenchPanel extends StatefulWidget {
  const PairingWorkbenchPanel({super.key, required this.controller});

  final AamController controller;

  @override
  State<PairingWorkbenchPanel> createState() => _PairingWorkbenchPanelState();
}

class _PairingWorkbenchPanelState extends State<PairingWorkbenchPanel> {
  String? _selectedTotemId;
  String? _selectedCourseId;
  String? _selectedStudentId;
  bool _onlyUnpaired = false;
  bool _busyPairing = false;
  final _searchCtrl = TextEditingController();
  final _manualUidCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    _manualUidCtrl.dispose();
    super.dispose();
  }

  Totem? _activeTotem() {
    final activeList = widget.controller.totems.where((t) => !t.isRevoked).toList();
    if (activeList.isEmpty) return null;
    for (final t in activeList) {
      if (t.id == _selectedTotemId) return t;
    }
    return activeList.first;
  }

  Future<void> _toggleMode(Totem totem) async {
    try {
      await widget.controller.toggleTotemMode(totem, courseId: _selectedCourseId);
      if (mounted) {
        showAamSnack(
          context,
          totem.isPairing
              ? '${totem.name} pasado a modo Vinculación NFC.'
              : '${totem.name} vuelto a modo Asistencia.',
        );
      }
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> _simulateCard(Totem totem) async {
    try {
      if (!totem.isPairing) {
        await widget.controller.toggleTotemMode(totem, courseId: _selectedCourseId);
      }
      final res = await widget.controller.simulateScan(
        totem.id,
        tagUid: _manualUidCtrl.text.trim(),
      );
      final uid = (res['card_uid'] ?? '').toString();
      _manualUidCtrl.text = uid;
      if (mounted) {
        showAamSnack(context, 'Tarjeta simulada en ${totem.name}: $uid');
      }
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> _vincular(Totem totem, Student student, String uid) async {
    setState(() => _busyPairing = true);
    try {
      await widget.controller.pairStudentCard(
        studentId: student.id,
        cardUid: uid,
        totemId: totem.id,
        forceReassign: false,
      );
      _manualUidCtrl.clear();
      if (mounted) {
        showAamSnack(context, 'Tarjeta $uid vinculada a ${student.fullName}.');
      }
    } on AamApiException catch (e) {
      if (e.statusCode == 409 && mounted) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Tarjeta ya asignada'),
            content: Text('${e.message}\n\n¿Querés reasignar esta tarjeta SUBE a ${student.fullName}?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(backgroundColor: AamColors.warning, foregroundColor: Colors.white),
                child: const Text('Reasignar tarjeta'),
              ),
            ],
          ),
        );
        if (confirmed == true) {
          await widget.controller.pairStudentCard(
            studentId: student.id,
            cardUid: uid,
            totemId: totem.id,
            forceReassign: true,
          );
          _manualUidCtrl.clear();
          if (mounted) showAamSnack(context, 'Tarjeta reasignada a ${student.fullName}.');
        }
      } else if (mounted) {
        showAamSnack(context, e.toString(), isError: true);
      }
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busyPairing = false);
    }
  }

  Future<void> _unlinkStudent(Student student) async {
    try {
      await widget.controller.unlinkStudentCard(student.id);
      if (mounted) showAamSnack(context, 'Tarjeta desvinculada de ${student.fullName}.');
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final totems = widget.controller.totems.where((t) => !t.isRevoked).toList();
    final activeTotem = _activeTotem();

    if (activeTotem == null) {
      return Center(
        child: AamCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.sensors_off_rounded, size: 42, color: theme.textSec),
              const SizedBox(height: 10),
              Text('No hay tótems activos disponibles para vinculación.', style: theme.uiText(size: 15, weight: FontWeight.w700)),
              const SizedBox(height: 12),
              AamPrimaryButton(
                label: 'Ir a Tótems ESP32',
                icon: Icons.add_rounded,
                onPressed: () => widget.controller.setSection(AamNavSection.totems),
              ),
            ],
          ),
        ),
      );
    }

    final liveState = widget.controller.scanStateFor(activeTotem.id);
    if (liveState.scannedUid.isNotEmpty && _manualUidCtrl.text != liveState.scannedUid) {
      _manualUidCtrl.text = liveState.scannedUid;
    }

    final filteredStudents = widget.controller.students.where((s) {
      if (_selectedCourseId != null && _selectedCourseId!.isNotEmpty && s.courseId != _selectedCourseId) {
        return false;
      }
      if (_onlyUnpaired && s.hasCard) return false;
      final q = _searchCtrl.text.trim().toLowerCase();
      if (q.isNotEmpty) {
        final hay = '${s.fullName} ${s.dni} ${s.courseName} ${s.nfcUid ?? ''}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    Student? selectedStudent;
    for (final s in filteredStudents) {
      if (s.id == _selectedStudentId) {
        selectedStudent = s;
        break;
      }
    }
    selectedStudent ??= filteredStudents.firstOrNull;

    final effectiveUid = _manualUidCtrl.text.trim().isNotEmpty ? _manualUidCtrl.text.trim() : liveState.scannedUid;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AamSectionHeader(
            title: 'Web de Vinculación NFC',
            subtitle: 'Pasá un tótem ESP32 a modo vinculación, apoyá la tarjeta SUBE y asignala al alumno en tiempo real por SSE.',
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final t in totems)
                _StationSelectorChip(
                  totem: t,
                  selected: t.id == activeTotem.id,
                  onTap: () => setState(() => _selectedTotemId = t.id),
                ),
            ],
          ),
          const SizedBox(height: 18),
          AamCard(
            borderColor: activeTotem.isPairing ? AamColors.cyan.withValues(alpha: 0.65) : theme.border,
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    gradient: activeTotem.isPairing ? AamColors.brandGradient : null,
                    color: activeTotem.isPairing ? null : theme.surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.nfc_rounded,
                    color: activeTotem.isPairing ? Colors.white : theme.textSec,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(activeTotem.name, style: theme.uiText(size: 16, weight: FontWeight.w800)),
                          AamPill(
                            label: activeTotem.online ? 'ESP32 Online' : 'ESP32 En espera',
                            color: activeTotem.online ? AamColors.success : theme.textSec,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${activeTotem.location} • Estado actual: ${activeTotem.isPairing ? 'VINCULACIÓN (${activeTotem.formattedTimer})' : 'ASISTENCIA'}',
                        style: theme.uiText(size: 12.5, color: theme.textSec),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      children: [
                        Text(
                          activeTotem.isPairing ? 'Modo Vinculación' : 'Modo Asistencia',
                          style: theme.uiText(
                            size: 12.5,
                            weight: FontWeight.w700,
                            color: activeTotem.isPairing ? AamColors.cyan : theme.textSec,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Switch(
                          value: activeTotem.isPairing,
                          activeThumbColor: AamColors.cyan,
                          onChanged: (_) => _toggleMode(activeTotem),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoCols = constraints.maxWidth >= 960;
              final leftCol = _LiveScanColumn(
                totem: activeTotem,
                liveState: liveState,
                manualUidCtrl: _manualUidCtrl,
                history: widget.controller.pairingHistory,
                onChangedUid: () => setState(() {}),
                onSimulate: () => _simulateCard(activeTotem),
              );
              final rightCol = _StudentPickerColumn(
                courses: widget.controller.courses,
                selectedCourseId: _selectedCourseId,
                onlyUnpaired: _onlyUnpaired,
                searchCtrl: _searchCtrl,
                students: filteredStudents,
                selectedStudent: selectedStudent,
                effectiveUid: effectiveUid,
                busy: _busyPairing,
                onCourseChanged: (cid) => setState(() {
                  _selectedCourseId = cid;
                  _selectedStudentId = null;
                }),
                onOnlyUnpairedChanged: (val) => setState(() => _onlyUnpaired = val),
                onSearchChanged: () => setState(() {}),
                onSelectStudent: (st) => setState(() => _selectedStudentId = st.id),
                onPair: selectedStudent == null || effectiveUid.isEmpty
                    ? null
                    : () => _vincular(activeTotem, selectedStudent!, effectiveUid),
                onUnlink: selectedStudent != null && selectedStudent.hasCard
                    ? () => _unlinkStudent(selectedStudent!)
                    : null,
              );

              if (!twoCols) {
                return Column(children: [leftCol, const SizedBox(height: 16), rightCol]);
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: leftCol),
                  const SizedBox(width: 16),
                  Expanded(flex: 6, child: rightCol),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _StationSelectorChip extends StatelessWidget {
  const _StationSelectorChip({
    required this.totem,
    required this.selected,
    required this.onTap,
  });

  final Totem totem;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AamColors.emerald.withValues(alpha: 0.14) : theme.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AamColors.emerald : theme.border,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AamLiveDot(active: totem.online, color: totem.online ? AamColors.success : theme.textSec),
            const SizedBox(width: 9),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(totem.name, style: theme.uiText(size: 13, weight: FontWeight.w700)),
                Text(
                  totem.isPairing ? 'Vinculando (${totem.formattedTimer})' : totem.location,
                  style: theme.uiText(
                    size: 11,
                    color: totem.isPairing ? AamColors.cyan : theme.textSec,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveScanColumn extends StatelessWidget {
  const _LiveScanColumn({
    required this.totem,
    required this.liveState,
    required this.manualUidCtrl,
    required this.history,
    required this.onChangedUid,
    required this.onSimulate,
  });

  final Totem totem;
  final LiveScanState liveState;
  final TextEditingController manualUidCtrl;
  final List<PairingHistoryEntry> history;
  final VoidCallback onChangedUid;
  final VoidCallback onSimulate;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final uid = manualUidCtrl.text.trim().isNotEmpty ? manualUidCtrl.text.trim() : liveState.scannedUid;
    final prev = liveState.previousOwner;
    final fmt = DateFormat('HH:mm:ss');

    return Column(
      children: [
        AamCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Lectura NFC en Vivo', style: theme.uiText(size: 16, weight: FontWeight.w800)),
                  AamPill(
                    label: totem.isPairing ? 'Escuchando /device/attendance' : 'Pausado',
                    color: totem.isPairing ? AamColors.cyan : theme.textSec,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: totem.isPairing
                      ? AamColors.cyan.withValues(alpha: 0.08)
                      : theme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: uid.isNotEmpty ? AamColors.emerald : theme.border,
                    width: uid.isNotEmpty ? 1.5 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'UID DETECTADO',
                      style: theme.monoText(size: 11, color: theme.textSec, letterSpacing: 1.0),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      uid.isNotEmpty
                          ? uid
                          : (totem.isPairing
                              ? 'Apoyá una tarjeta SUBE en el tótem...'
                              : 'Activá el switch de Modo Vinculación arriba'),
                      style: uid.isNotEmpty
                          ? theme.monoText(size: 24, weight: FontWeight.w700, color: theme.accent, letterSpacing: 1.8)
                          : theme.uiText(size: 14, color: theme.textSec),
                    ),
                    if (prev != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: AamColors.warning.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AamColors.warning.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.warning_amber_rounded, size: 17, color: AamColors.warning),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Tarjeta actualmente asignada a ${prev.studentName} (${prev.courseName}, DNI ${prev.dni}). Si vinculás se pedirá reasignación.',
                                style: theme.uiText(size: 12, weight: FontWeight.w600, color: AamColors.warning),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text('Ingreso manual o prueba de UID (4 o 7 bytes hex)', style: theme.uiText(size: 12.5, weight: FontWeight.w700)),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: manualUidCtrl,
                      onChanged: (_) => onChangedUid(),
                      style: theme.monoText(size: 13),
                      decoration: const InputDecoration(
                        hintText: 'Ej: 04A1B2C3 o 04112233445566',
                        prefixIcon: Icon(Icons.tag_rounded, size: 18),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  AamSecondaryButton(
                    label: 'Simular NFC',
                    icon: Icons.tap_and_play_rounded,
                    color: AamColors.cyan,
                    onPressed: onSimulate,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AamCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Historial de la Sesión', style: theme.uiText(size: 15, weight: FontWeight.w800)),
              const SizedBox(height: 10),
              if (history.isEmpty)
                Text('Todavía no vinculaste tarjetas en esta sesión.', style: theme.uiText(size: 13, color: theme.textSec))
              else
                for (final h in history.take(6))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_rounded, size: 16, color: AamColors.success),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${h.studentName} (${h.courseName})',
                            style: theme.uiText(size: 13, weight: FontWeight.w600),
                          ),
                        ),
                        AamPill(label: h.cardUid, color: AamColors.emerald, mono: true),
                        const SizedBox(width: 8),
                        Text(fmt.format(h.pairedAt), style: theme.monoText(size: 11, color: theme.textSec)),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StudentPickerColumn extends StatelessWidget {
  const _StudentPickerColumn({
    required this.courses,
    required this.selectedCourseId,
    required this.onlyUnpaired,
    required this.searchCtrl,
    required this.students,
    required this.selectedStudent,
    required this.effectiveUid,
    required this.busy,
    required this.onCourseChanged,
    required this.onOnlyUnpairedChanged,
    required this.onSearchChanged,
    required this.onSelectStudent,
    required this.onPair,
    required this.onUnlink,
  });

  final List<Course> courses;
  final String? selectedCourseId;
  final bool onlyUnpaired;
  final TextEditingController searchCtrl;
  final List<Student> students;
  final Student? selectedStudent;
  final String effectiveUid;
  final bool busy;
  final ValueChanged<String?> onCourseChanged;
  final ValueChanged<bool> onOnlyUnpairedChanged;
  final VoidCallback onSearchChanged;
  final ValueChanged<Student> onSelectStudent;
  final VoidCallback? onPair;
  final VoidCallback? onUnlink;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;

    return AamCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Seleccionar Alumno Destino', style: theme.uiText(size: 16, weight: FontWeight.w800)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 210,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: theme.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: theme.border),
                  ),
                  child: DropdownButton<String>(
                    value: selectedCourseId ?? '',
                    isExpanded: true,
                    underline: const SizedBox.shrink(),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('Todos los cursos')),
                      for (final c in courses) DropdownMenuItem(value: c.id, child: Text(c.name)),
                    ],
                    onChanged: (v) => onCourseChanged(v == '' ? null : v),
                  ),
                ),
              ),
              SizedBox(
                width: 210,
                child: TextField(
                  controller: searchCtrl,
                  onChanged: (_) => onSearchChanged(),
                  decoration: const InputDecoration(
                    hintText: 'Buscar nombre o DNI...',
                    prefixIcon: Icon(Icons.search_rounded, size: 18),
                    isDense: true,
                  ),
                ),
              ),
              FilterChip(
                label: const Text('Solo sin tarjeta'),
                selected: onlyUnpaired,
                onSelected: onOnlyUnpairedChanged,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 290,
            decoration: BoxDecoration(
              color: theme.surface.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.border),
            ),
            child: students.isEmpty
                ? Center(child: Text('No hay alumnos con ese filtro.', style: theme.uiText(color: theme.textSec)))
                : ListView.separated(
                    padding: const EdgeInsets.all(8),
                    itemCount: students.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, idx) {
                      final st = students[idx];
                      final selected = selectedStudent?.id == st.id;
                      return InkWell(
                        onTap: () => onSelectStudent(st),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: selected ? AamColors.emerald.withValues(alpha: 0.14) : theme.card,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: selected ? AamColors.emerald : theme.border),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                                size: 18,
                                color: selected ? AamColors.emerald : theme.textSec,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(st.fullName, style: theme.uiText(size: 13.5, weight: FontWeight.w700)),
                                    Text('DNI ${st.dni} • ${st.courseName}', style: theme.uiText(size: 11.5, color: theme.textSec)),
                                  ],
                                ),
                              ),
                              if (st.hasCard)
                                AamPill(label: st.nfcUid!, color: AamColors.success, mono: true)
                              else
                                AamPill(label: 'Sin tarjeta', color: theme.textSec),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: AamPrimaryButton(
                  label: selectedStudent == null
                      ? 'Seleccioná un alumno'
                      : effectiveUid.isEmpty
                          ? 'Escaneá o ingresá un UID'
                          : 'Vincular $effectiveUid a ${selectedStudent?.firstName ?? ''}',
                  icon: Icons.link_rounded,
                  loading: busy,
                  onPressed: onPair,
                ),
              ),
              if (onUnlink != null) ...[
                const SizedBox(width: 10),
                AamSecondaryButton(
                  label: 'Desvincular',
                  icon: Icons.link_off_rounded,
                  color: AamColors.danger,
                  onPressed: onUnlink,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

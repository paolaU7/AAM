import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/aam_models.dart';
import '../../state/aam_controller.dart';

/// Sección "Ajustes": configuración y reglas generales del sistema.
/// No incluye gestión de alumnos, cursos ni cuentas (tienen su propia sección).
class SettingsPanel extends StatefulWidget {
  const SettingsPanel({super.key, required this.controller});

  final AamController controller;

  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel> {
  SchoolSettings? get _s => widget.controller.settings;

  late final _nameCtrl = TextEditingController(text: _s?.institutionName ?? '');
  late final _startCtrl = TextEditingController(text: _s?.defaultStartTime ?? '07:30');
  late final _lateCtrl = TextEditingController(text: '${_s?.lateToleranceMinutes ?? 15}');
  late final _absCtrl = TextEditingController(text: '${_s?.absentAfterMinutes ?? 60}');
  late final _pairCtrl = TextEditingController(text: '${((_s?.pairingTimeoutSeconds ?? 600) / 60).round()}');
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
          pairingTimeoutSeconds: (int.tryParse(_pairCtrl.text.trim()) ?? 10) * 60,
        ),
      );
      if (mounted) showAamSnack(context, 'Ajustes guardados.');
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(TextEditingController ctrl, String label, String help, {String? suffix, TextInputType? keyboard}) {
    final theme = AamThemeController.instance;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: ctrl,
            keyboardType: keyboard,
            decoration: InputDecoration(labelText: label, suffixText: suffix),
          ),
          const SizedBox(height: 6),
          Text(help, style: theme.uiText(size: 12.5, color: theme.textSec, height: 1.4)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(40, 8, 40, 40),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AamSectionHeader(
              title: 'Ajustes',
              subtitle: 'Reglas generales de funcionamiento del sistema. Se aplican a todos los cursos y tótems.',
            ),
            const SizedBox(height: 22),
            AamCard(
              accent: AamColors.sky,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AamCardHeader(title: 'Institución'),
                  const SizedBox(height: 14),
                  _field(_nameCtrl, 'Nombre de la institución', 'Se usa para identificar a la escuela en el sistema.'),
                ],
              ),
            ),
            const SizedBox(height: 20),
            AamCard(
              accent: AamColors.gold,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AamCardHeader(
                    title: 'Reglas de asistencia',
                    subtitle: 'Definen cómo se clasifica cada ingreso (presente, tarde o ausente con presencia).',
                  ),
                  const SizedBox(height: 14),
                  _field(
                    _startCtrl,
                    'Horario de ingreso por defecto (HH:MM)',
                    'Se usa para los cursos que todavía no tienen un horario propio cargado.',
                  ),
                  _field(
                    _lateCtrl,
                    'Tolerancia para llegar tarde',
                    'Si el alumno ingresa dentro de este margen después del horario, se registra como presente. Pasado ese margen, se registra como tarde.',
                    suffix: 'minutos',
                    keyboard: TextInputType.number,
                  ),
                  _field(
                    _absCtrl,
                    'Ausente con presencia después de',
                    'Si el alumno ingresa más tarde que esto, queda registrado como "ausente con presencia".',
                    suffix: 'minutos',
                    keyboard: TextInputType.number,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            AamCard(
              accent: AamColors.cyan,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AamCardHeader(
                    title: 'Vinculación de pulseras',
                    subtitle:
                        'Cuánto tiempo queda un tótem esperando pulseras para vincular antes de volver solo a modo asistencia.',
                  ),
                  const SizedBox(height: 14),
                  _field(
                    _pairCtrl,
                    'Duración del modo vinculación',
                    'Pasado este tiempo, el tótem vuelve automáticamente a registrar asistencia.',
                    suffix: 'minutos',
                    keyboard: TextInputType.number,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            AamPrimaryButton(label: 'Guardar ajustes', icon: Icons.save_rounded, loading: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';

/// Ancho máximo del contenido: el panel se diseña para celular y en pantallas
/// grandes se muestra centrado con el mismo ancho.
const double kPrecMaxWidth = 640;

/// Estados que maneja el preceptor (todo lo que no es presente/tarde cuenta como ausente).
class AttStatus {
  const AttStatus(this.value, this.label, this.color, this.icon);
  final String value;
  final String label;
  final Color color;
  final IconData icon;

  static const present = AttStatus('present', 'Presente', AamColors.success, Icons.check_circle_rounded);
  static const late = AttStatus('late', 'Tarde', AamColors.warning, Icons.schedule_rounded);
  static const absent = AttStatus('absent', 'Ausente', AamColors.danger, Icons.cancel_rounded);
  static const all = [present, late, absent];

  static AttStatus of(String status) => switch (status) {
    'present' => present,
    'late' => late,
    _ => absent,
  };
}

/// Etiqueta exacta para estados especiales que pueden venir de otros sistemas.
String detailedStatusLabel(String status) => switch (status) {
  'absent_with_presence' => 'Ausente con presencia',
  'non_computable_absence' => 'Ausencia no computable',
  _ => AttStatus.of(status).label,
};

const _weekdays = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _months = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

DateTime parseYmd(String ymd) => DateTime.tryParse(ymd) ?? DateTime.now();
String ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// "viernes 28 de noviembre"
String longDate(String ymdDate) {
  final d = parseYmd(ymdDate);
  return '${_weekdays[d.weekday - 1]} ${d.day} de ${_months[d.month - 1]}';
}

/// "28/11/2026"
String shortDate(String ymdDate) {
  final d = parseYmd(ymdDate);
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

String hhmm(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

String capitalize(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Centra el contenido con ancho de celular.
class PrecWidth extends StatelessWidget {
  const PrecWidth({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: kPrecMaxWidth),
      child: child,
    ),
  );
}

/// Píldora de estado de asistencia.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status, this.big = false});
  final String status;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final s = AttStatus.of(status);
    final theme = AamThemeController.instance;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: big ? 14 : 10, vertical: big ? 8 : 5),
      decoration: BoxDecoration(
        color: s.color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: s.color.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(s.icon, size: big ? 18 : 14, color: theme.tint(s.color)),
          const SizedBox(width: 5),
          Text(
            s.label,
            style: theme.uiText(size: big ? 14 : 12, weight: FontWeight.w700, color: theme.tint(s.color)),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta chica de total (Presentes / Tarde / Ausentes).
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, required this.color, this.selected = false, this.onTap});
  final String label;
  final int value;
  final Color color;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: selected ? 0.24 : 0.12),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: color.withValues(alpha: selected ? 0.9 : 0.4),
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('$value', style: theme.displayText(size: 34, color: theme.tint(color))),
              const SizedBox(height: 2),
              Text(
                label,
                style: theme.uiText(size: 12.5, weight: FontWeight.w600, color: theme.text.withValues(alpha: 0.9)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mensaje de estado vacío / error centrado.
class PrecEmpty extends StatelessWidget {
  const PrecEmpty({super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        children: [
          Icon(icon, size: 48, color: theme.textSec),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.uiText(size: 16, weight: FontWeight.w700),
          ),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: theme.uiText(size: 13.5, color: theme.textSec, height: 1.45),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    );
  }
}

/// Botón ancho y alto, cómodo para usar con el dedo.
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.color,
    this.loading = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final Color? color;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AamColors.primary;
    final theme = AamThemeController.instance;
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton.icon(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: c,
          foregroundColor: Colors.white,
          disabledBackgroundColor: c.withValues(alpha: 0.4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: theme.uiText(size: 15, weight: FontWeight.w700),
        ),
        icon: loading
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : Icon(icon, size: 22),
        label: Text(label),
      ),
    );
  }
}

/// Fila de tarjetas de totales con la misma altura.
class StatRow extends StatelessWidget {
  const StatRow({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: children[i])],
      ],
    ),
  );
}

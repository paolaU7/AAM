import 'package:flutter/material.dart';
import '../theme/aam_theme.dart';

/// Tarjeta de vidrio: fondo translúcido, borde degradado y brillo suave
/// del color de acento (si se pasa uno).
class AamCard extends StatelessWidget {
  const AamCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(22),
    this.borderColor,
    this.backgroundColor,
    this.accent,
    this.onTap,
    this.radius = 20,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Color de borde liso (compatibilidad); si hay [accent], gana el acento.
  final Color? borderColor;
  final Color? backgroundColor;

  /// Color de acento: borde degradado + glow, como en las tarjetas del diseño.
  final Color? accent;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final glow = accent ?? (borderColor != null && borderColor != theme.border ? borderColor : null);
    final br = BorderRadius.circular(radius);

    Widget content = CustomPaint(
      foregroundPainter: _GradientBorderPainter(radius: radius, accent: glow, fallback: borderColor ?? theme.border),
      child: Padding(padding: padding, child: child),
    );

    if (onTap != null) {
      content = Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: br,
          onTap: onTap,
          hoverColor: theme.isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0x0A1A2445),
          child: content,
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: br,
        gradient: backgroundColor == null
            ? LinearGradient(
                colors: theme.isDark
                    ? [Colors.white.withValues(alpha: 0.075), Colors.white.withValues(alpha: 0.035)]
                    : [Colors.white.withValues(alpha: 0.88), Colors.white.withValues(alpha: 0.66)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: backgroundColor,
        boxShadow: [
          if (glow != null) BoxShadow(color: glow.withValues(alpha: 0.18), blurRadius: 26, spreadRadius: -4),
          BoxShadow(
            color: theme.isDark ? Colors.black.withValues(alpha: 0.25) : const Color(0x1A1A2445),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(borderRadius: br, child: content),
    );
  }
}

class _GradientBorderPainter extends CustomPainter {
  _GradientBorderPainter({required this.radius, required this.accent, required this.fallback});

  final double radius;
  final Color? accent;
  final Color fallback;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect.deflate(0.75), Radius.circular(radius));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = accent != null ? 1.5 : 1;
    if (accent != null) {
      paint.shader = LinearGradient(
        colors: [accent!, accent!.withValues(alpha: 0.35), accent!.withValues(alpha: 0.75)],
        stops: const [0.0, 0.55, 1.0],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(rect);
    } else {
      paint.shader = LinearGradient(
        colors: AamThemeController.instance.isDark
            ? [Colors.white.withValues(alpha: 0.22), fallback.withValues(alpha: 0.08), Colors.white.withValues(alpha: 0.14)]
            : [const Color(0x331A2445), const Color(0x141A2445), const Color(0x261A2445)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(rect);
    }
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _GradientBorderPainter old) =>
      old.accent != accent || old.radius != radius || old.fallback != fallback;
}

/// Ícono en círculo lleno con degradé (como los badges del diseño).
class AamIconBadge extends StatelessWidget {
  const AamIconBadge({super.key, required this.icon, required this.color, this.size = 54});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final hsl = HSLColor.fromColor(color);
    final darker = hsl.withLightness((hsl.lightness - 0.18).clamp(0.0, 1.0)).toColor();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [color, darker], begin: Alignment.topLeft, end: Alignment.bottomRight),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 16)],
      ),
      child: Icon(icon, color: Colors.white, size: size * 0.48),
    );
  }
}

/// Tarjeta KPI con el layout del diseño: badge circular, título, valor,
/// descripción en mono y flecha.
class AamKpiCard extends StatelessWidget {
  const AamKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
    this.onTap,
  });

  final String label;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return AamCard(
      accent: color,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(24, 22, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AamIconBadge(icon: icon, color: color),
              const Spacer(),
              Text(value, style: theme.displayText(size: 32)),
            ],
          ),
          const SizedBox(height: 16),
          Text(label, style: theme.uiText(size: 17, weight: FontWeight.w600)),
          const SizedBox(height: 8),
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  subtitle,
                  style: theme.monoText(size: 12, color: theme.textSec).copyWith(height: 1.5),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.arrow_forward_rounded, size: 20, color: theme.text.withValues(alpha: 0.85)),
            ],
          ),
        ],
      ),
    );
  }
}

class AamPill extends StatelessWidget {
  const AamPill({super.key, required this.label, required this.color, this.icon, this.mono = false});

  final String label;
  final Color color;
  final IconData? icon;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final fg = theme.tint(color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 13, color: fg), const SizedBox(width: 5)],
          Text(
            label,
            style: mono
                ? theme.monoText(size: 11.5, weight: FontWeight.w600, color: fg)
                : theme.uiText(size: 12, weight: FontWeight.w600, color: fg),
          ),
        ],
      ),
    );
  }
}

class AamLiveDot extends StatefulWidget {
  const AamLiveDot({super.key, required this.active, this.color});

  final bool active;
  final Color? color;

  @override
  State<AamLiveDot> createState() => _AamLiveDotState();
}

class _AamLiveDotState extends State<AamLiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
    if (widget.active) {
      _anim.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant AamLiveDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active) {
      if (widget.active) {
        _anim.repeat(reverse: true);
      } else {
        _anim.stop();
      }
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.color ?? (widget.active ? AamColors.success : AamColors.warning);
    if (!widget.active) {
      return Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: col, shape: BoxShape.circle),
      );
    }
    return FadeTransition(
      opacity: Tween<double>(begin: 0.4, end: 1.0).animate(_anim),
      child: Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          color: col,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: col.withValues(alpha: 0.6), blurRadius: 8)],
        ),
      ),
    );
  }
}

class AamPrimaryButton extends StatelessWidget {
  const AamPrimaryButton({super.key, required this.label, required this.onPressed, this.icon, this.loading = false});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final disabled = onPressed == null || loading;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: disabled ? null : AamColors.brandGradient,
        color: disabled ? theme.surfaceStrong : null,
        borderRadius: BorderRadius.circular(14),
        boxShadow: disabled
            ? null
            : [BoxShadow(color: AamColors.primary.withValues(alpha: 0.45), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: ElevatedButton.icon(
        onPressed: disabled ? null : onPressed,
        icon: loading
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : Icon(icon ?? Icons.check_rounded, size: 18),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          disabledForegroundColor: theme.textSec,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: theme.uiText(size: 13.5, weight: FontWeight.w600),
        ),
      ),
    );
  }
}

class AamSecondaryButton extends StatelessWidget {
  const AamSecondaryButton({super.key, required this.label, required this.onPressed, this.icon, this.color});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final fg = color ?? theme.text;
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon ?? Icons.tune_rounded, size: 17, color: fg),
      label: Text(
        label,
        style: theme.uiText(size: 13, weight: FontWeight.w600, color: fg),
      ),
      style: OutlinedButton.styleFrom(
        backgroundColor: theme.isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white.withValues(alpha: 0.7),
        side: BorderSide(color: color?.withValues(alpha: 0.5) ?? theme.border),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

/// Encabezado de sección con título serif grande ("Hola, equipo.").
class AamSectionHeader extends StatelessWidget {
  const AamSectionHeader({super.key, required this.title, required this.subtitle, this.trailing});

  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.displayText(size: narrow ? 34 : 50)),
        const SizedBox(height: 10),
        Text(
          subtitle,
          style: theme.uiText(size: narrow ? 14 : 16.5, color: theme.text.withValues(alpha: 0.9), height: 1.4),
        ),
      ],
    );
    if (trailing == null) return heading;
    if (narrow) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [heading, const SizedBox(height: 16), trailing!]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: heading),
        const SizedBox(width: 16),
        trailing!,
      ],
    );
  }
}

void showAamSnack(BuildContext context, String message, {bool isError = false}) {
  if (!context.mounted) return;
  final theme = AamThemeController.instance;
  final color = isError ? AamColors.danger : AamColors.success;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(message, style: theme.uiText(size: 13.5))),
          ],
        ),
        backgroundColor: theme.dialogBg,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: color.withValues(alpha: 0.5)),
        ),
        duration: const Duration(seconds: 3),
      ),
    );
}

String formatStatusLabel(String status) {
  return switch (status) {
    'present' => 'Presente',
    'late' => 'Tarde',
    'absent_with_presence' => 'Ausente c/ pres.',
    'absent' => 'Ausente',
    'non_computable_absence' => 'No computable',
    _ => status,
  };
}

Color statusColor(String status) {
  return switch (status) {
    'present' => AamColors.success,
    'late' => AamColors.warning,
    'absent_with_presence' => AamColors.info,
    'absent' => AamColors.danger,
    'non_computable_absence' => AamColors.violet,
    _ => AamColors.darkTextSec,
  };
}

String formatSourceLabel(String source) {
  return switch (source) {
    'nfc' => 'NFC',
    'dni' => 'DNI',
    'manual' => 'Manual',
    'qr' => 'QR',
    _ => source.toUpperCase(),
  };
}

/// Diálogo de confirmación con el estilo del sistema. Devuelve true si se confirma.
Future<bool> showAamConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirmar',
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(width: 420, child: Text(message)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        ElevatedButton(
          style: danger ? ElevatedButton.styleFrom(backgroundColor: AamColors.danger, foregroundColor: Colors.white) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Título de bloque dentro de una tarjeta, con subtítulo opcional y acciones a la derecha.
class AamCardHeader extends StatelessWidget {
  const AamCardHeader({super.key, required this.title, this.subtitle, this.actions = const []});

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.displayText(size: 24)),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: theme.uiText(size: 13, color: theme.textSec, height: 1.4)),
              ],
            ],
          ),
        ),
        if (actions.isNotEmpty) Wrap(spacing: 10, runSpacing: 10, children: actions),
      ],
    );
  }
}

/// Crea los TextEditingController de un diálogo y los libera recién cuando el
/// diálogo desaparece del árbol (después de su animación de cierre).
/// Liberarlos apenas termina showDialog rompe el árbol de widgets en debug.
class AamTextControllers extends StatefulWidget {
  const AamTextControllers({super.key, required this.initialTexts, required this.builder});

  final List<String> initialTexts;
  final Widget Function(BuildContext context, List<TextEditingController> controllers) builder;

  @override
  State<AamTextControllers> createState() => _AamTextControllersState();
}

class _AamTextControllersState extends State<AamTextControllers> {
  late final List<TextEditingController> _controllers = [for (final t in widget.initialTexts) TextEditingController(text: t)];

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controllers);
}

/// Tabla que ocupa todo el ancho disponible. Si las columnas no entran (pantallas
/// chicas), se puede desplazar horizontalmente en lugar de comprimirse.
class AamFullWidthTable extends StatelessWidget {
  const AamFullWidthTable({super.key, required this.table});

  final DataTable table;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: constraints.maxWidth),
          child: table,
        ),
      ),
    );
  }
}

/// Coincidencia de búsqueda sin distinguir mayúsculas ni tildes.
bool aamMatches(String query, Iterable<String> fields) {
  String norm(String s) {
    const from = 'áéíóúüñÁÉÍÓÚÜÑ';
    const to = 'aeiouunAEIOUUN';
    final b = StringBuffer();
    for (final ch in s.split('')) {
      final i = from.indexOf(ch);
      b.write(i >= 0 ? to[i] : ch);
    }
    return b.toString().toLowerCase();
  }

  final q = norm(query.trim());
  if (q.isEmpty) return true;
  return norm(fields.join(' ')).contains(q);
}

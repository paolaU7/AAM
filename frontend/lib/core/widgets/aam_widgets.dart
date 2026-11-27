import 'package:flutter/material.dart';
import '../theme/aam_theme.dart';

class AamCard extends StatelessWidget {
  const AamCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.borderColor,
    this.backgroundColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? theme.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor ?? theme.border),
      ),
      child: child,
    );
  }
}

class AamKpiCard extends StatelessWidget {
  const AamKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return AamCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.uiText(size: 12, weight: FontWeight.w600, color: theme.textSec)),
                const SizedBox(height: 2),
                Text(value, style: theme.uiText(size: 24, weight: FontWeight.w800)),
                Text(subtitle, style: theme.uiText(size: 11.5, color: theme.textSec), overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AamPill extends StatelessWidget {
  const AamPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.mono = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: mono
                ? theme.monoText(size: 11.5, weight: FontWeight.w600, color: color)
                : theme.uiText(size: 12, weight: FontWeight.w600, color: color),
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
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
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
          boxShadow: [BoxShadow(color: col.withValues(alpha: 0.6), blurRadius: 6)],
        ),
      ),
    );
  }
}

class AamPrimaryButton extends StatelessWidget {
  const AamPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null || loading;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: disabled ? null : AamColors.brandGradient,
        color: disabled ? AamThemeController.instance.border : null,
        borderRadius: BorderRadius.circular(10),
      ),
      child: ElevatedButton.icon(
        onPressed: disabled ? null : onPressed,
        icon: loading
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : Icon(icon ?? Icons.check_rounded, size: 18),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: Colors.white,
          disabledForegroundColor: AamThemeController.instance.textSec,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: AamThemeController.instance.uiText(size: 13.5, weight: FontWeight.w700),
        ),
      ),
    );
  }
}

class AamSecondaryButton extends StatelessWidget {
  const AamSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
  });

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
      label: Text(label, style: theme.uiText(size: 13, weight: FontWeight.w600, color: fg)),
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: color?.withValues(alpha: 0.45) ?? theme.border),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}

class AamSectionHeader extends StatelessWidget {
  const AamSectionHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.uiText(size: 20, weight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(subtitle, style: theme.uiText(size: 13, color: theme.textSec)),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ],
    );
  }
}

void showAamSnack(BuildContext context, String message, {bool isError = false}) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AamColors.danger : AamColors.emerald,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
    _ => status,
  };
}

Color statusColor(String status) {
  return switch (status) {
    'present' => AamColors.success,
    'late' => AamColors.warning,
    'absent_with_presence' => AamColors.info,
    'absent' => AamColors.danger,
    _ => AamColors.darkTextSec,
  };
}

String formatSourceLabel(String source) {
  return switch (source) {
    'nfc' => 'NFC',
    'dni' => 'DNI',
    'manual' => 'Manual',
    _ => source.toUpperCase(),
  };
}

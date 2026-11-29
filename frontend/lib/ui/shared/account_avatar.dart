import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../state/aam_controller.dart';

/// Iniciales para avatares: "Dirección" -> "DI", "Ana Pérez" -> "AP".
String initialsOf(String? name) {
  final parts = (name ?? '').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) {
    final p = parts.first;
    return (p.length >= 2 ? p.substring(0, 2) : p).toUpperCase();
  }
  return (parts[0][0] + parts[1][0]).toUpperCase();
}

/// Foto de perfil de una cuenta, siempre circular y del mismo tamaño. Si la cuenta no
/// tiene foto, muestra un avatar predeterminado con sus iniciales.
class AccountAvatar extends StatelessWidget {
  const AccountAvatar({super.key, required this.controller, required this.accountId, required this.name, this.size = 36});

  final AamController controller;
  final String accountId;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final photo = controller.avatarFor(accountId);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: photo == null
            ? const LinearGradient(
                colors: [Color(0xFF8D9BE6), Color(0xFF5B6CFF)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        border: Border.all(color: theme.isDark ? Colors.white.withValues(alpha: 0.35) : const Color(0x331A2445), width: 1.5),
        image: photo == null ? null : DecorationImage(image: MemoryImage(photo), fit: BoxFit.cover),
      ),
      alignment: Alignment.center,
      child: photo == null
          ? Text(
              initialsOf(name),
              style: theme.uiText(size: size * 0.36, weight: FontWeight.w700, color: Colors.white),
            )
          : null,
    );
  }
}

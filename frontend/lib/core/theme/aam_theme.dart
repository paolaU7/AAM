import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const double kAamHeaderHeight = 84.0;
const double kAamSidebarWidth = 272.0;

/// Paleta "glass night": fondo azul noche con luces cálidas difusas,
/// tarjetas translúcidas con borde degradado de color.
class AamColors {
  // Fondo
  static const Color night = Color(0xFF0A1128);
  static const Color nightDeep = Color(0xFF060B1C);
  static const Color nightSoft = Color(0xFF131C3A);

  // Sidebar
  static const Color sidebarBg = Color(0xE60B132C);
  static const Color sidebarHover = Color(0x14FFFFFF);
  static const Color sidebarBorder = Color(0x1AFFFFFF);

  // Marca: azul/índigo de la píldora seleccionada
  static const Color primary = Color(0xFF4F63F5);
  static const Color primaryLight = Color(0xFF6E7BFF);
  static const LinearGradient brandGradient = LinearGradient(
    colors: [Color(0xFF3F55E8), Color(0xFF6672FF)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  // Acentos de tarjetas (como en el diseño)
  static const Color cyan = Color(0xFF38C8E8);
  static const Color teal = Color(0xFF2DD4BF);
  static const Color pink = Color(0xFFE879A8);
  static const Color gold = Color(0xFFE2B04A);
  static const Color violet = Color(0xFF8B7CF6);
  static const Color sky = Color(0xFF3B9BEA);

  // Superficies translúcidas
  static const Color glass = Color(0x14FFFFFF);
  static const Color glassStrong = Color(0x1FFFFFFF);
  static const Color glassBorder = Color(0x24FFFFFF);
  static const Color dialogBg = Color(0xFF141D3D);

  // Texto
  static const Color darkText = Color(0xFFF4F6FC);
  static const Color darkTextSec = Color(0xFFAEB7D1);
  static const Color darkTextMuted = Color(0xFF7E89A8);

  // Semánticos
  static const Color success = Color(0xFF34D399);
  static const Color warning = Color(0xFFF5B544);
  static const Color danger = Color(0xFFF87171);
  static const Color info = Color(0xFF60A5FA);
}

/// Tema visual. El panel de administración puede usar modo claro u oscuro (preferencia
/// guardada por el administrador); el panel de preceptores y el login son siempre oscuros.
class AamThemeController extends ChangeNotifier {
  static final AamThemeController instance = AamThemeController._();
  AamThemeController._();

  bool _isDark = true;
  bool get isDark => _isDark;

  /// Cambia el modo. [notify] en false permite aplicarlo durante un build sin reconstruir.
  void setDark(bool dark, {bool notify = true}) {
    if (_isDark == dark) return;
    _isDark = dark;
    if (notify) notifyListeners();
  }

  // --- Colores según el modo ---
  Color get bg => _isDark ? AamColors.night : const Color(0xFFEEF1F8);
  Color get card => _isDark ? AamColors.glass : const Color(0xB8FFFFFF);
  Color get surface => _isDark ? const Color(0x0FFFFFFF) : const Color(0x0A1A2445);
  Color get surfaceStrong => _isDark ? const Color(0x1AFFFFFF) : const Color(0x141A2445);
  Color get border => _isDark ? AamColors.glassBorder : const Color(0x241A2445);
  Color get text => _isDark ? AamColors.darkText : const Color(0xFF111A33);
  Color get textSec => _isDark ? AamColors.darkTextSec : const Color(0xFF4A5675);
  Color get textMuted => _isDark ? AamColors.darkTextMuted : const Color(0xFF7782A0);
  Color get accent => _isDark ? AamColors.primaryLight : AamColors.primary;
  Color get dialogBg => _isDark ? AamColors.dialogBg : const Color(0xFFFFFFFF);
  /// Fondo de filas de listas (alumnos, historial).
  Color get row => _isDark ? const Color(0x0DFFFFFF) : const Color(0xD9FFFFFF);
  /// Barra de navegación inferior del panel de preceptores.
  Color get navBar => _isDark ? const Color(0xEB070E26) : const Color(0xF2FFFFFF);
  Color get sidebarTop => _isDark ? const Color(0xF00A1230) : const Color(0xF2FFFFFF);
  Color get sidebarBottom => _isDark ? const Color(0xE60C1535) : const Color(0xE6F4F6FC);
  Color get sidebarBorder => _isDark ? AamColors.sidebarBorder : const Color(0x1F1A2445);
  Color get sidebarHover => _isDark ? AamColors.sidebarHover : const Color(0x0F1A2445);

  /// Versión legible de un color de acento sobre el fondo actual (en modo claro,
  /// los acentos pastel se oscurecen para que el texto tenga contraste).
  Color tint(Color c) {
    if (_isDark) return c;
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness((hsl.lightness * 0.62).clamp(0.0, 1.0)).toColor();
  }

  TextStyle uiText({double size = 14, FontWeight weight = FontWeight.w500, Color? color, double? height}) {
    return GoogleFonts.inter(fontSize: size, fontWeight: weight, color: color ?? text, height: height);
  }

  TextStyle monoText({double size = 13, FontWeight weight = FontWeight.w500, Color? color, double? letterSpacing}) {
    return GoogleFonts.jetBrainsMono(fontSize: size, fontWeight: weight, color: color ?? text, letterSpacing: letterSpacing);
  }

  /// Títulos grandes en serif ("Hola, equipo.").
  TextStyle displayText({double size = 44, Color? color, double? height}) {
    return GoogleFonts.dmSerifDisplay(fontSize: size, fontWeight: FontWeight.w400, color: color ?? text, height: height ?? 1.1);
  }

  ThemeData buildThemeData() {
    final base = ThemeData(
      brightness: _isDark ? Brightness.dark : Brightness.light,
      useMaterial3: true,
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: dialogBg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AamColors.primary,
        brightness: _isDark ? Brightness.dark : Brightness.light,
        primary: accent,
        secondary: AamColors.cyan,
        surface: dialogBg,
      ),
    );
    final radius12 = BorderRadius.circular(12);
    final radius14 = BorderRadius.circular(14);

    return base.copyWith(
      textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(bodyColor: text, displayColor: text),
      dividerColor: border,
      dividerTheme: DividerThemeData(color: border, thickness: 1),
      iconTheme: IconThemeData(color: textSec),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: _isDark ? const Color(0x0FFFFFFF) : const Color(0xCCFFFFFF),
        hintStyle: uiText(size: 13.5, color: textMuted),
        labelStyle: uiText(size: 13.5, color: textSec),
        prefixIconColor: textSec,
        suffixIconColor: textSec,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: radius14,
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius14,
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius14,
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: dialogBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: border),
        ),
        titleTextStyle: displayText(size: 26),
        contentTextStyle: uiText(size: 14, color: textSec, height: 1.45),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: dialogBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: radius14,
          side: BorderSide(color: border),
        ),
        textStyle: uiText(size: 13.5),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(dialogBg),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: radius14,
              side: BorderSide(color: border),
            ),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: dialogBg,
        contentTextStyle: uiText(size: 13.5),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: radius14,
          side: BorderSide(color: border),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          textStyle: uiText(size: 13.5, weight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: radius12),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AamColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          textStyle: uiText(size: 13.5, weight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: radius12),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AamColors.primary,
          foregroundColor: Colors.white,
          textStyle: uiText(size: 13.5, weight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: radius12),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          side: BorderSide(color: border),
          shape: RoundedRectangleBorder(borderRadius: radius12),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? AamColors.primary.withValues(alpha: 0.85) : surface,
          ),
          foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : textSec),
          side: WidgetStatePropertyAll(BorderSide(color: border)),
          textStyle: WidgetStatePropertyAll(uiText(size: 13, weight: FontWeight.w600)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: AamColors.primary.withValues(alpha: _isDark ? 0.35 : 0.18),
        side: BorderSide(color: border),
        labelStyle: uiText(size: 12.5, weight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : textSec),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AamColors.primary : surfaceStrong),
        trackOutlineColor: WidgetStatePropertyAll(border),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: accent),
      dataTableTheme: DataTableThemeData(
        headingTextStyle: monoText(size: 11.5, weight: FontWeight.w600, color: textMuted, letterSpacing: 0.6),
        dataTextStyle: uiText(size: 13.5),
        dividerThickness: 0.6,
        headingRowColor: WidgetStatePropertyAll(_isDark ? const Color(0x08FFFFFF) : const Color(0x0A1A2445)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: dialogBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: border),
        ),
        textStyle: uiText(size: 12),
      ),
      drawerTheme: DrawerThemeData(backgroundColor: bg),
    );
  }
}

/// Fondo de toda la app: noche azul con luces cálidas desenfocadas
/// (evoca una biblioteca fuera de foco detrás de un vidrio).
class AamBackdrop extends StatelessWidget {
  const AamBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = AamThemeController.instance.isDark;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: dark
                  ? const [AamColors.nightDeep, AamColors.night, Color(0xFF1A1C33), Color(0xFF2A2230)]
                  : const [Color(0xFFF7F8FC), Color(0xFFEEF1FA), Color(0xFFF2EEF6), Color(0xFFF8F0E8)],
              stops: const [0.0, 0.35, 0.7, 1.0],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 70, sigmaY: 70),
          child: CustomPaint(painter: _BokehPainter(dark: dark)),
        ),
        // Velo para mantener contraste con el texto
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: dark
                  ? const [Color(0xCC070C1F), Color(0x80070C1F), Color(0x66070C1F)]
                  : const [Color(0xB3FFFFFF), Color(0x66FFFFFF), Color(0x4DFFFFFF)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _BokehPainter extends CustomPainter {
  const _BokehPainter({required this.dark});

  final bool dark;

  static const _darkSpots = <(double, double, double, Color)>[
    // (x, y, radio relativo, color)
    (0.62, 0.18, 0.16, Color(0xFFB9783A)),
    (0.84, 0.30, 0.20, Color(0xFFC98B45)),
    (0.95, 0.10, 0.12, Color(0xFFE0A85A)),
    (0.74, 0.62, 0.18, Color(0xFF7A4E33)),
    (0.92, 0.78, 0.16, Color(0xFFA0683C)),
    (0.48, 0.42, 0.14, Color(0xFF3A4A7A)),
    (0.30, 0.15, 0.16, Color(0xFF26386E)),
    (0.40, 0.88, 0.18, Color(0xFF2B3566)),
    (0.10, 0.70, 0.18, Color(0xFF16224A)),
  ];

  // Las mismas luces, en tonos pastel para el modo claro.
  static const _lightSpots = <(double, double, double, Color)>[
    (0.62, 0.18, 0.16, Color(0xFFF6D3AE)),
    (0.84, 0.30, 0.20, Color(0xFFF9DDBB)),
    (0.95, 0.10, 0.12, Color(0xFFFBE6C6)),
    (0.74, 0.62, 0.18, Color(0xFFEFD1C2)),
    (0.92, 0.78, 0.16, Color(0xFFF4D8BE)),
    (0.48, 0.42, 0.14, Color(0xFFCBD5F5)),
    (0.30, 0.15, 0.16, Color(0xFFD3DCFA)),
    (0.40, 0.88, 0.18, Color(0xFFD9D4F7)),
    (0.10, 0.70, 0.18, Color(0xFFDCE4FB)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.shortestSide;
    for (final (x, y, r, color) in dark ? _darkSpots : _lightSpots) {
      final paint = Paint()..color = color.withValues(alpha: dark ? 0.75 : 0.85);
      canvas.drawCircle(Offset(size.width * x, size.height * y), base * r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BokehPainter oldDelegate) => oldDelegate.dark != dark;
}

/// Logo oficial de AAM (imagen). Hay dos versiones para que siempre se lea:
/// - sobre fondos oscuros: tarjeta clara con texto oscuro (`aam_logo_on_dark.png`)
/// - sobre fondos claros: tarjeta azul noche con texto blanco (`aam_logo_on_light.png`)
class AamBrandMark extends StatelessWidget {
  const AamBrandMark({super.key, this.size = 36, this.darkSurface});

  /// Alto del logo en píxeles lógicos (el ancho sale de la proporción de la imagen).
  final double size;

  /// true si el logo va sobre un fondo oscuro. Si es null, sigue el modo del tema.
  final bool? darkSurface;

  static const String onDarkAsset = 'assets/brand/aam_logo_on_dark.png';
  static const String onLightAsset = 'assets/brand/aam_logo_on_light.png';

  @override
  Widget build(BuildContext context) {
    final darkSurface = this.darkSurface ?? AamThemeController.instance.isDark;
    return Semantics(
      label: 'AAM',
      image: true,
      child: Image.asset(
        darkSurface ? onDarkAsset : onLightAsset,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Text(
          'AAM',
          style: GoogleFonts.inter(
            color: darkSurface ? Colors.white : AamColors.night,
            fontSize: size * 0.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

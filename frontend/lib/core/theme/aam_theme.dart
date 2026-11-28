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

/// El diseño es oscuro por definición; el controller se mantiene para que
/// los widgets lean los colores desde un solo lugar.
class AamThemeController extends ChangeNotifier {
  static final AamThemeController instance = AamThemeController._();
  AamThemeController._();

  bool get isDark => true;

  Color get bg => AamColors.night;
  Color get card => AamColors.glass;
  Color get surface => const Color(0x0FFFFFFF);
  Color get border => AamColors.glassBorder;
  Color get text => AamColors.darkText;
  Color get textSec => AamColors.darkTextSec;
  Color get accent => AamColors.primaryLight;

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
      brightness: Brightness.dark,
      useMaterial3: true,
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: AamColors.dialogBg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AamColors.primary,
        brightness: Brightness.dark,
        primary: AamColors.primaryLight,
        secondary: AamColors.cyan,
        surface: AamColors.dialogBg,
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
        fillColor: const Color(0x0FFFFFFF),
        hintStyle: uiText(size: 13.5, color: AamColors.darkTextMuted),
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
          borderSide: const BorderSide(color: AamColors.primaryLight, width: 1.5),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AamColors.dialogBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: border),
        ),
        titleTextStyle: displayText(size: 26),
        contentTextStyle: uiText(size: 14, color: textSec, height: 1.45),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AamColors.dialogBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: radius14,
          side: BorderSide(color: border),
        ),
        textStyle: uiText(size: 13.5),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(AamColors.dialogBg),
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
        backgroundColor: AamColors.dialogBg,
        contentTextStyle: uiText(size: 13.5),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: radius14,
          side: BorderSide(color: border),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AamColors.primaryLight,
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
            (s) => s.contains(WidgetState.selected) ? AamColors.primary.withValues(alpha: 0.85) : const Color(0x0AFFFFFF),
          ),
          foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : textSec),
          side: WidgetStatePropertyAll(BorderSide(color: border)),
          textStyle: WidgetStatePropertyAll(uiText(size: 13, weight: FontWeight.w600)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: const Color(0x0FFFFFFF),
        selectedColor: AamColors.primary.withValues(alpha: 0.35),
        side: BorderSide(color: border),
        labelStyle: uiText(size: 12.5, weight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : textSec),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? AamColors.primary : const Color(0x1FFFFFFF),
        ),
        trackOutlineColor: WidgetStatePropertyAll(border),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: AamColors.primaryLight),
      dataTableTheme: DataTableThemeData(
        headingTextStyle: monoText(size: 11.5, weight: FontWeight.w600, color: AamColors.darkTextMuted, letterSpacing: 0.6),
        dataTextStyle: uiText(size: 13.5),
        dividerThickness: 0.6,
        headingRowColor: const WidgetStatePropertyAll(Color(0x08FFFFFF)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: AamColors.dialogBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: border),
        ),
        textStyle: uiText(size: 12),
      ),
      drawerTheme: const DrawerThemeData(backgroundColor: AamColors.night),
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
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [AamColors.nightDeep, AamColors.night, Color(0xFF1A1C33), Color(0xFF2A2230)],
              stops: [0.0, 0.35, 0.7, 1.0],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 70, sigmaY: 70),
          child: const CustomPaint(painter: _BokehPainter()),
        ),
        // Velo oscuro para mantener contraste con el texto
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xCC070C1F), Color(0x80070C1F), Color(0x66070C1F)],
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
  const _BokehPainter();

  static const _spots = <(double, double, double, Color)>[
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

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.shortestSide;
    for (final (x, y, r, color) in _spots) {
      final paint = Paint()..color = color.withValues(alpha: 0.75);
      canvas.drawCircle(Offset(size.width * x, size.height * y), base * r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Logo oficial de AAM (imagen). Hay dos versiones para que siempre se lea:
/// - sobre fondos oscuros: tarjeta clara con texto oscuro (`aam_logo_on_dark.png`)
/// - sobre fondos claros: tarjeta azul noche con texto blanco (`aam_logo_on_light.png`)
class AamBrandMark extends StatelessWidget {
  const AamBrandMark({super.key, this.size = 36, this.darkSurface = true});

  /// Alto del logo en píxeles lógicos (el ancho sale de la proporción de la imagen).
  final double size;

  /// true si el logo va sobre un fondo oscuro (default: toda la app es oscura).
  final bool darkSurface;

  static const String onDarkAsset = 'assets/brand/aam_logo_on_dark.png';
  static const String onLightAsset = 'assets/brand/aam_logo_on_light.png';

  @override
  Widget build(BuildContext context) {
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

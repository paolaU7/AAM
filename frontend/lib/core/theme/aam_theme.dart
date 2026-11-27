import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const double kAamHeaderHeight = 64.0;
const double kAamSidebarWidth = 256.0;

class AamColors {
  static const Color deepSlate = Color(0xFF0D1519);
  static const Color sidebarBg = Color(0xFF0B1215);
  static const Color sidebarHover = Color(0xFF152229);
  static const Color sidebarBorder = Color(0xFF1F303A);

  static const Color emerald = Color(0xFF0D9488);
  static const Color cyan = Color(0xFF06B6D4);
  static const LinearGradient brandGradient = LinearGradient(
    colors: [emerald, cyan],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Light palette
  static const Color lightBg = Color(0xFFF3F6F6);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightSurface = Color(0xFFEAF0F1);
  static const Color lightBorder = Color(0xFFDCE4E6);
  static const Color lightText = Color(0xFF0F172A);
  static const Color lightTextSec = Color(0xFF526373);

  // Dark palette
  static const Color darkBg = Color(0xFF0B1215);
  static const Color darkCard = Color(0xFF131E24);
  static const Color darkSurface = Color(0xFF18262E);
  static const Color darkBorder = Color(0xFF22323B);
  static const Color darkText = Color(0xFFF0F5F6);
  static const Color darkTextSec = Color(0xFF91A4AE);

  // Semantic colors
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color danger = Color(0xFFEF4444);
  static const Color info = Color(0xFF0EA5E9);
}

class AamThemeController extends ChangeNotifier {
  static final AamThemeController instance = AamThemeController._();
  AamThemeController._();

  bool _isDark = false;
  bool get isDark => _isDark;

  void toggle() {
    _isDark = !_isDark;
    notifyListeners();
  }

  void setDark(bool dark) {
    if (_isDark == dark) return;
    _isDark = dark;
    notifyListeners();
  }

  Color get bg => _isDark ? AamColors.darkBg : AamColors.lightBg;
  Color get card => _isDark ? AamColors.darkCard : AamColors.lightCard;
  Color get surface => _isDark ? AamColors.darkSurface : AamColors.lightSurface;
  Color get border => _isDark ? AamColors.darkBorder : AamColors.lightBorder;
  Color get text => _isDark ? AamColors.darkText : AamColors.lightText;
  Color get textSec => _isDark ? AamColors.darkTextSec : AamColors.lightTextSec;
  Color get accent => _isDark ? AamColors.cyan : AamColors.emerald;

  TextStyle uiText({
    double size = 14,
    FontWeight weight = FontWeight.w500,
    Color? color,
    double? height,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: size,
      fontWeight: weight,
      color: color ?? text,
      height: height,
    );
  }

  TextStyle monoText({
    double size = 13,
    FontWeight weight = FontWeight.w600,
    Color? color,
    double? letterSpacing,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: size,
      fontWeight: weight,
      color: color ?? text,
      letterSpacing: letterSpacing,
    );
  }

  ThemeData buildThemeData() {
    final brightness = _isDark ? Brightness.dark : Brightness.light;
    final base = ThemeData(
      brightness: brightness,
      useMaterial3: true,
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AamColors.emerald,
        brightness: brightness,
        primary: AamColors.emerald,
        secondary: AamColors.cyan,
        surface: card,
      ),
    );
    return base.copyWith(
      textTheme: GoogleFonts.plusJakartaSansTextTheme(base.textTheme),
      dividerColor: border,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: _isDark ? AamColors.darkSurface : AamColors.lightBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AamColors.emerald, width: 1.5),
        ),
      ),
    );
  }
}

class AamBrandMark extends StatelessWidget {
  const AamBrandMark({
    super.key,
    this.size = 36,
    this.showWordmark = true,
    this.darkSurface = true,
  });

  final double size;
  final bool showWordmark;
  final bool darkSurface;

  @override
  Widget build(BuildContext context) {
    final titleCol = darkSurface ? Colors.white : AamThemeController.instance.text;
    final subCol = darkSurface ? AamColors.darkTextSec : AamThemeController.instance.textSec;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            gradient: AamColors.brandGradient,
            borderRadius: BorderRadius.circular(size * 0.28),
            boxShadow: [
              BoxShadow(
                color: AamColors.emerald.withValues(alpha: 0.35),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: CustomPaint(
            painter: _AamWavePainter(),
            child: Center(
              child: Text(
                'A',
                style: GoogleFonts.plusJakartaSans(
                  color: Colors.white,
                  fontSize: size * 0.48,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
        if (showWordmark) ...[
          const SizedBox(width: 11),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'AAM',
                style: GoogleFonts.plusJakartaSans(
                  color: titleCol,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              Text(
                'Attendance Hub',
                style: GoogleFonts.plusJakartaSans(
                  color: subCol,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _AamWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.26)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    final rect1 = Rect.fromCircle(center: Offset(size.width * 0.78, size.height * 0.28), radius: size.width * 0.22);
    final rect2 = Rect.fromCircle(center: Offset(size.width * 0.78, size.height * 0.28), radius: size.width * 0.36);
    canvas.drawArc(rect1, 0.2, 1.3, false, paint);
    canvas.drawArc(rect2, 0.2, 1.3, false, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

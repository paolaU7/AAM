import 'package:flutter/material.dart';
import 'core/theme/aam_theme.dart';
import 'state/aam_controller.dart';
import 'ui/login/login_screen.dart';
import 'ui/preceptor/preceptor_shell.dart';
import 'ui/shell/aam_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(AamApp(controller: AamController()..init()));
}

class AamApp extends StatelessWidget {
  const AamApp({super.key, required this.controller});

  final AamController controller;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return AnimatedBuilder(
      animation: Listenable.merge([theme, controller]),
      builder: (context, _) {
        // Cada usuario elige su tema (Dirección y preceptores); el login es siempre oscuro.
        theme.setDark(!(controller.isAuthenticated && controller.lightMode), notify: false);
        return MaterialApp(
          title: 'AAM — Automatic Attendance Manager',
          debugShowCheckedModeBanner: false,
          theme: theme.buildThemeData(),
          // Al cambiar de modo se reconstruye todo (los widgets constantes también leen el tema).
          home: KeyedSubtree(key: ValueKey(theme.isDark), child: _buildHome()),
        );
      },
    );
  }

  Widget _buildHome() {
    if (controller.restoringSession) {
      return const AamBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AamBrandMark(size: 90),
                SizedBox(height: 24),
                CircularProgressIndicator(color: AamColors.primaryLight),
              ],
            ),
          ),
        ),
      );
    }
    if (!controller.isAuthenticated) {
      return LoginScreen(controller: controller);
    }
    // Dirección usa el panel de administración; los preceptores, su panel mobile-first.
    if (!controller.isAdmin) {
      return PreceptorShell(controller: controller);
    }
    return AamShell(controller: controller);
  }
}

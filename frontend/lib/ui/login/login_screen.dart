import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../state/aam_controller.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.controller});

  final AamController controller;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController(text: 'admin@aam.edu.ar');
  final _passCtrl = TextEditingController(text: 'admin123');
  bool _obscure = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit([String? overrideEmail, String? overridePass]) async {
    final email = (overrideEmail ?? _emailCtrl.text).trim();
    final pass = overridePass ?? _passCtrl.text;
    if (email.isEmpty || pass.isEmpty) {
      setState(() => _error = 'Completá correo y contraseña.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.controller.login(email, pass);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final wide = MediaQuery.sizeOf(context).width >= 920;

    return Scaffold(
      backgroundColor: theme.bg,
      body: Row(
        children: [
          if (wide) Expanded(flex: 11, child: _BrandShowcase()),
          Expanded(
            flex: 9,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!wide) ...[
                        const Center(child: AamBrandMark(size: 44, darkSurface: false)),
                        const SizedBox(height: 24),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Consola Operativa',
                              style: theme.uiText(size: 26, weight: FontWeight.w800),
                            ),
                          ),
                          IconButton(
                            tooltip: theme.isDark ? 'Modo claro' : 'Modo oscuro',
                            onPressed: theme.toggle,
                            icon: Icon(
                              theme.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                              color: theme.textSec,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Ingresá para administrar tótems ESP32, vincular tarjetas SUBE en vivo y auditar asistencias.',
                        style: theme.uiText(size: 13.5, color: theme.textSec, height: 1.45),
                      ),
                      const SizedBox(height: 24),
                      AamCard(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Correo institucional', style: theme.uiText(size: 12.5, weight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                hintText: 'admin@aam.edu.ar',
                                prefixIcon: Icon(Icons.alternate_email_rounded, size: 18),
                              ),
                              onSubmitted: (_) => _submit(),
                            ),
                            const SizedBox(height: 16),
                            Text('Contraseña', style: theme.uiText(size: 12.5, weight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _passCtrl,
                              obscureText: _obscure,
                              decoration: InputDecoration(
                                hintText: '••••••••',
                                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
                                suffixIcon: IconButton(
                                  onPressed: () => setState(() => _obscure = !_obscure),
                                  icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
                                ),
                              ),
                              onSubmitted: (_) => _submit(),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  color: AamColors.danger.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(color: AamColors.danger.withValues(alpha: 0.35)),
                                ),
                                child: Text(
                                  _error!,
                                  style: theme.uiText(size: 12.5, color: AamColors.danger, weight: FontWeight.w600),
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            AamPrimaryButton(
                              label: 'Ingresar a AAM',
                              icon: Icons.login_rounded,
                              loading: _submitting,
                              onPressed: () => _submit(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      AamCard(
                        padding: const EdgeInsets.all(14),
                        backgroundColor: theme.surface,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Acceso rápido de desarrollo',
                              style: theme.uiText(size: 12, weight: FontWeight.w700, color: theme.textSec),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: AamSecondaryButton(
                                    label: 'Admin Demo',
                                    icon: Icons.admin_panel_settings_outlined,
                                    onPressed: _submitting
                                        ? null
                                        : () {
                                            _emailCtrl.text = 'admin@aam.edu.ar';
                                            _passCtrl.text = 'admin123';
                                            _submit('admin@aam.edu.ar', 'admin123');
                                          },
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: AamSecondaryButton(
                                    label: 'Preceptor Demo',
                                    icon: Icons.badge_outlined,
                                    onPressed: _submitting
                                        ? null
                                        : () {
                                            _emailCtrl.text = 'preceptor@aam.edu.ar';
                                            _passCtrl.text = 'preceptor123';
                                            _submit('preceptor@aam.edu.ar', 'preceptor123');
                                          },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandShowcase extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AamColors.deepSlate, Color(0xFF0E252A), Color(0xFF0A1D22)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 52, vertical: 44),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AamBrandMark(size: 42, darkSurface: true),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AamColors.cyan.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AamColors.cyan.withValues(alpha: 0.35)),
            ),
            child: Text(
              'ARQUITECTURA TÓTEM + SSE EN VIVO',
              style: AamThemeController.instance.monoText(
                size: 11,
                weight: FontWeight.w700,
                color: AamColors.cyan,
                letterSpacing: 0.9,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Automatic Attendance\nManager',
            style: AamThemeController.instance.uiText(
              size: 40,
              weight: FontWeight.w800,
              color: Colors.white,
              height: 1.12,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Gestión integral centrada en tótems ESP32 (NFC MIFARE + teclado DNI + buffer LittleFS) y consola de vinculación instantánea por Server-Sent Events.',
            style: AamThemeController.instance.uiText(
              size: 15,
              color: AamColors.darkTextSec,
              height: 1.55,
            ),
          ),
          const SizedBox(height: 30),
          _FeatureLine(
            icon: Icons.sensors_rounded,
            title: 'Web de Vinculación en Tiempo Real',
            desc: 'Activá modo pairing en cualquier tótem y asigná tarjetas SUBE en 1 clic.',
          ),
          const SizedBox(height: 14),
          _FeatureLine(
            icon: Icons.memory_rounded,
            title: 'Compatibilidad Firmware ESP32 (21/11)',
            desc: 'Protocolo /device/health, /device/status, /device/attendance y /device/sync.',
          ),
          const SizedBox(height: 14),
          _FeatureLine(
            icon: Icons.cloud_done_outlined,
            title: 'Idempotencia ULID + Monitoreo Online',
            desc: 'Cero lecturas duplicadas tras cortes de red y heartbeat continuo de cada estación.',
          ),
          const Spacer(),
          Text(
            'AAM • Go + PostgreSQL + Flutter Web + ESP32',
            style: AamThemeController.instance.monoText(size: 11.5, color: AamColors.darkTextSec),
          ),
        ],
      ),
    );
  }
}

class _FeatureLine extends StatelessWidget {
  const _FeatureLine({required this.icon, required this.title, required this.desc});
  final IconData icon;
  final String title;
  final String desc;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AamColors.emerald.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AamColors.emerald.withValues(alpha: 0.4)),
          ),
          child: Icon(icon, color: AamColors.cyan, size: 19),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AamThemeController.instance.uiText(size: 14, weight: FontWeight.w700, color: Colors.white)),
              const SizedBox(height: 2),
              Text(desc, style: AamThemeController.instance.uiText(size: 12.5, color: AamColors.darkTextSec)),
            ],
          ),
        ),
      ],
    );
  }
}

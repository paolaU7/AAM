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

    return AamBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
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
                        if (!wide) ...[const Center(child: AamBrandMark(size: 64)), const SizedBox(height: 24)],
                        Text('Hola, equipo.', style: theme.displayText(size: 44)),
                        const SizedBox(height: 10),
                        Text(
                          'Ingresá para administrar tótems ESP32, vincular pulseras NFC en vivo y auditar asistencias.',
                          style: theme.uiText(size: 15, color: theme.text.withValues(alpha: 0.88), height: 1.5),
                        ),
                        const SizedBox(height: 28),
                        AamCard(
                          accent: AamColors.primaryLight,
                          padding: const EdgeInsets.all(26),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text('Correo institucional', style: theme.uiText(size: 13, weight: FontWeight.w600)),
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
                              Text('Contraseña', style: theme.uiText(size: 13, weight: FontWeight.w600)),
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
                          padding: const EdgeInsets.all(18),
                          accent: AamColors.teal,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Acceso rápido de desarrollo', style: theme.monoText(size: 12, color: theme.textSec)),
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
      ),
    );
  }
}

class _BrandShowcase extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(right: BorderSide(color: AamColors.sidebarBorder)),
      ),
      // Scroll + altura mínima: mantiene los Spacer en pantallas altas y no desborda en las bajas.
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 52, vertical: 44),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: (constraints.maxHeight - 88).clamp(0, double.infinity)),
            child: IntrinsicHeight(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AamBrandMark(size: 64),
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
                  Text('Automatic Attendance\nManager', style: AamThemeController.instance.displayText(size: 54, height: 1.05)),
                  const SizedBox(height: 14),
                  Text(
                    'Gestión integral centrada en tótems ESP32 (pulseras NFC + teclado DNI + buffer LittleFS) y consola de vinculación instantánea por Server-Sent Events.',
                    style: AamThemeController.instance.uiText(size: 15.5, color: AamColors.darkTextSec, height: 1.6),
                  ),
                  const SizedBox(height: 30),
                  _FeatureLine(
                    color: AamColors.sky,
                    icon: Icons.sensors_rounded,
                    title: 'Web de Vinculación en Tiempo Real',
                    desc: 'Activá modo pairing en cualquier tótem y asigná pulseras NFC en 1 clic.',
                  ),
                  const SizedBox(height: 14),
                  _FeatureLine(
                    color: AamColors.teal,
                    icon: Icons.memory_rounded,
                    title: 'Compatibilidad Firmware ESP32 (21/11)',
                    desc: 'Protocolo /device/health, /device/status, /device/attendance y /device/sync.',
                  ),
                  const SizedBox(height: 14),
                  _FeatureLine(
                    color: AamColors.pink,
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
            ),
          ),
        ),
      ),
    );
  }
}

class _FeatureLine extends StatelessWidget {
  const _FeatureLine({required this.icon, required this.title, required this.desc, required this.color});
  final IconData icon;
  final String title;
  final String desc;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AamIconBadge(icon: icon, color: color, size: 44),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.uiText(size: 15, weight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(desc, style: theme.monoText(size: 12, color: AamColors.darkTextSec).copyWith(height: 1.5)),
            ],
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/aam_models.dart';
import '../../state/aam_controller.dart';

class TotemsPanel extends StatelessWidget {
  const TotemsPanel({super.key, required this.controller});

  final AamController controller;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    // Lupa de la barra superior: filtra por nombre, ubicación o prefijo de la clave.
    final totems = [
      for (final t in controller.totems)
        if (aamMatches(controller.searchQuery, [t.name, t.location, t.apiKeyPrefix])) t,
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(40, 8, 40, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AamSectionHeader(
            title: 'Tótems y credenciales',
            subtitle: 'Administrá API keys para el firmware viejo (f3ba715), revisá heartbeats y probá lecturas sin hardware.',
            trailing: AamPrimaryButton(
              label: 'Registrar Tótem',
              icon: Icons.add_rounded,
              onPressed: () => _openCreateDialog(context),
            ),
          ),
          const SizedBox(height: 16),
          AamCard(
            backgroundColor: theme.surface,
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.wifi_tethering_rounded, color: AamColors.cyan, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Aprovisionamiento del Firmware ESP32 (AAM-Setup)',
                        style: theme.uiText(size: 14, weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Al encender sin config (o manteniendo BOOT 3s), el ESP32 levanta la red WiFi "AAM-Setup". '
                        'Entrá a http://192.168.4.1 y cargá la URL del backend (${controller.api.baseUrl}) junto con la API Key única generada aquí.',
                        style: theme.uiText(size: 12.5, color: theme.textSec, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (totems.isEmpty)
            AamCard(
              child: Text(
                controller.totems.isEmpty
                    ? 'Todavía no hay tótems registrados.'
                    : 'Ningún tótem coincide con "${controller.searchQuery}".',
                style: theme.uiText(color: theme.textSec),
              ),
            ),
          for (final t in totems) ...[
            _TotemCard(
              totem: t,
              controller: controller,
              onRotateKey: () => _rotateKey(context, t),
              onSimulate: () => _openSimulator(context, t),
            ),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }

  Future<void> _openCreateDialog(BuildContext context) async {
    final created = await showDialog<CreatedTotemResponse>(
      context: context,
      builder: (ctx) => AamTextControllers(
        initialTexts: ['', ''],
        builder: (ctx, c) {
          final nameCtrl = c[0];
          final locCtrl = c[1];
          return AlertDialog(
            title: const Text('Registrar nuevo tótem ESP32'),
            content: SizedBox(
              width: 400,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Nombre del tótem (ej. Tótem Entrada)'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: locCtrl,
                    decoration: const InputDecoration(labelText: 'Ubicación física (ej. Hall Planta Baja)'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
              ElevatedButton(
                onPressed: () async {
                  if (nameCtrl.text.trim().isEmpty) return;
                  try {
                    final res = await controller.createTotem(nameCtrl.text.trim(), locCtrl.text.trim());
                    if (ctx.mounted) Navigator.pop(ctx, res);
                  } catch (e) {
                    if (ctx.mounted) showAamSnack(ctx, e.toString(), isError: true);
                  }
                },
                child: const Text('Crear y generar API Key'),
              ),
            ],
          );
        },
      ),
    );

    if (created != null && context.mounted) {
      await _showApiKeyDialog(context, created);
    }
  }

  /// "Rotar API Key" explicado para cualquier persona: qué hace, cuándo usarlo y qué pasa después.
  Future<void> _rotateKey(BuildContext context, Totem totem) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cambiar clave de conexión'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ExplainBlock(
                icon: Icons.help_outline_rounded,
                color: AamColors.sky,
                title: '¿Qué hace?',
                text:
                    'Cada tótem usa una clave secreta para conectarse al sistema, como si fuera una contraseña. '
                    'Esta opción crea una clave nueva para "${totem.name}" y la anterior deja de funcionar en ese mismo momento.',
              ),
              const SizedBox(height: 14),
              const _ExplainBlock(
                icon: Icons.lightbulb_outline_rounded,
                color: AamColors.gold,
                title: '¿Cuándo conviene usarla?',
                text:
                    'Si creés que otra persona conoce la clave, si perdiste la clave, '
                    'o si reemplazaste o reseteaste el tótem.',
              ),
              const SizedBox(height: 14),
              const _ExplainBlock(
                icon: Icons.warning_amber_rounded,
                color: AamColors.warning,
                title: '¿Qué pasa después?',
                text:
                    'El tótem deja de registrar asistencias hasta que le cargues la clave nueva. '
                    'Tené el tótem a mano antes de confirmar: el paso a paso aparece en la pantalla siguiente.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cambiar clave')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final res = await controller.rotateTotemKey(totem.id);
      if (context.mounted) await _showApiKeyDialog(context, res, rotated: true);
    } catch (e) {
      if (context.mounted) showAamSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> _showApiKeyDialog(BuildContext context, CreatedTotemResponse created, {bool rotated = false}) {
    final theme = AamThemeController.instance;
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(rotated ? 'Nueva clave de ${created.totem.name}' : 'API Key de ${created.totem.name}'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                rotated
                    ? 'Listo, la clave anterior ya no funciona. Para que el tótem vuelva a registrar asistencias:\n'
                          '1. Copiá la clave nueva (se muestra una sola vez).\n'
                          '2. Mantené apretado el botón BOOT del tótem 3 segundos: va a crear la red WiFi "AAM-Setup".\n'
                          '3. Conectate a esa red desde un celular o computadora, entrá a http://192.168.4.1 y pegá la clave.'
                    : 'Esta clave se muestra una sola vez. Pegala en el portal cautivo WiFi "AAM-Setup" del ESP32.',
                style: theme.uiText(size: 13, color: theme.textSec, height: 1.5),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AamColors.primaryLight),
                ),
                child: SelectableText(
                  created.apiKey,
                  style: theme.monoText(size: 14, weight: FontWeight.w700, color: theme.accent),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: created.apiKey));
              showAamSnack(ctx, 'API Key copiada al portapapeles.');
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Copiar'),
          ),
          ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendido')),
        ],
      ),
    );
  }

  Future<void> _openSimulator(BuildContext context, Totem totem) async {
    bool useDni = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AamTextControllers(
        initialTexts: ['04A1B2C3', ''],
        builder: (ctx, c) {
          final uidCtrl = c[0];
          final dniCtrl = c[1];
          return StatefulBuilder(
            builder: (ctx, setModalState) => AlertDialog(
              title: Text('Simular lectura en ${totem.name}'),
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Pulsera NFC'), icon: Icon(Icons.nfc_rounded)),
                        ButtonSegment(value: true, label: Text('Teclado DNI'), icon: Icon(Icons.dialpad_rounded)),
                      ],
                      selected: {useDni},
                      onSelectionChanged: (s) => setModalState(() => useDni = s.first),
                    ),
                    const SizedBox(height: 14),
                    if (!useDni)
                      TextField(
                        controller: uidCtrl,
                        decoration: const InputDecoration(labelText: 'UID Hex (ej. 04A1B2C3 o 04112233445566)'),
                      )
                    else
                      TextField(
                        controller: dniCtrl,
                        decoration: const InputDecoration(labelText: 'DNI del alumno (ej. 47100204)'),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
                ElevatedButton(
                  onPressed: () async {
                    try {
                      final res = await controller.simulateScan(
                        totem.id,
                        tagUid: useDni ? null : uidCtrl.text.trim(),
                        dni: useDni ? dniCtrl.text.trim() : null,
                      );
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                        final msg = res['status'] == 'pairing_scanned'
                            ? 'Pulsera enviada al panel de vinculación: ${res['card_uid']}'
                            : 'Lectura procesada: ${res['student_name']} (${formatStatusLabel((res['status'] ?? '').toString())})';
                        showAamSnack(context, msg);
                      }
                    } catch (e) {
                      if (ctx.mounted) showAamSnack(ctx, e.toString(), isError: true);
                    }
                  },
                  child: const Text('Enviar al backend'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TotemCard extends StatelessWidget {
  const _TotemCard({required this.totem, required this.controller, required this.onRotateKey, required this.onSimulate});

  final Totem totem;
  final AamController controller;
  final VoidCallback onRotateKey;
  final VoidCallback onSimulate;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final lastSeenLabel = totem.lastSeenAt == null
        ? 'Sin heartbeat aún'
        : 'Último ping: ${DateFormat('HH:mm:ss').format(totem.lastSeenAt!.toLocal())}';

    return AamCard(
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: (totem.isRevoked ? AamColors.danger : AamColors.primaryLight).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.memory_rounded, color: totem.isRevoked ? AamColors.danger : AamColors.primaryLight),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(totem.name, style: theme.uiText(size: 16, weight: FontWeight.w800)),
                        AamPill(
                          label: totem.isRevoked ? 'Revocado' : (totem.online ? 'Online' : 'Offline'),
                          color: totem.isRevoked ? AamColors.danger : (totem.online ? AamColors.success : theme.textSec),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${totem.location} • $lastSeenLabel • ${totem.todayScans} lecturas hoy',
                      style: theme.uiText(size: 12.5, color: theme.textSec),
                    ),
                    const SizedBox(height: 6),
                    AamPill(label: 'Key: ${totem.apiKeyPrefix}••••', color: AamColors.info, mono: true),
                  ],
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AamSecondaryButton(
                label: 'Simular Escaneo',
                icon: Icons.tap_and_play_rounded,
                color: AamColors.cyan,
                onPressed: totem.isRevoked ? null : onSimulate,
              ),
              AamSecondaryButton(
                label: totem.isPairing ? 'Pasar a Asistencia' : 'Modo Vinculación',
                icon: Icons.nfc_rounded,
                onPressed: totem.isRevoked
                    ? null
                    : () async {
                        try {
                          await controller.toggleTotemMode(totem);
                        } catch (e) {
                          if (context.mounted) showAamSnack(context, e.toString(), isError: true);
                        }
                      },
              ),
              Tooltip(
                message: 'Crea una clave nueva para este tótem. La anterior deja de funcionar.',
                child: AamSecondaryButton(label: 'Cambiar clave de conexión', icon: Icons.key_rounded, onPressed: onRotateKey),
              ),
              AamSecondaryButton(
                label: totem.isRevoked ? 'Restaurar' : 'Revocar',
                icon: totem.isRevoked ? Icons.restore_rounded : Icons.block_rounded,
                color: totem.isRevoked ? AamColors.success : AamColors.danger,
                onPressed: () async {
                  try {
                    await controller.toggleRevokeTotem(totem);
                    if (context.mounted) {
                      showAamSnack(context, totem.isRevoked ? 'Tótem restaurado.' : 'Tótem revocado.');
                    }
                  } catch (e) {
                    if (context.mounted) showAamSnack(context, e.toString(), isError: true);
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Bloque de explicación con ícono, título y texto simple.
class _ExplainBlock extends StatelessWidget {
  const _ExplainBlock({required this.icon, required this.color, required this.title, required this.text});

  final IconData icon;
  final Color color;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.uiText(size: 14, weight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text(text, style: theme.uiText(size: 13, color: theme.textSec, height: 1.45)),
            ],
          ),
        ),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/preceptor_models.dart';
import '../../state/aam_controller.dart';

/// Nombre, color e ícono de cada estado de un aviso.
class NoticeStatusMeta {
  const NoticeStatusMeta(this.value, this.label, this.color, this.icon);
  final String value;
  final String label;
  final Color color;
  final IconData icon;

  static const pending = NoticeStatusMeta('pending', 'Pendiente', AamColors.info, Icons.mark_email_unread_outlined);
  static const noted = NoticeStatusMeta('noted', 'A tener en cuenta', AamColors.gold, Icons.push_pin_outlined);
  static const resolved = NoticeStatusMeta('resolved', 'Resuelto', AamColors.success, Icons.task_alt_rounded);
  static const ignored = NoticeStatusMeta('ignored', 'Ignorado', Color(0xFF8A94AD), Icons.visibility_off_outlined);
  static const all = [pending, noted, resolved, ignored];

  static NoticeStatusMeta of(String status) => all.firstWhere((m) => m.value == status, orElse: () => pending);
}

String noticeDate(DateTime d) {
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.day)}/${two(l.month)}/${l.year} ${two(l.hour)}:${two(l.minute)}';
}

class NoticeStatusPill extends StatelessWidget {
  const NoticeStatusPill({super.key, required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final m = NoticeStatusMeta.of(status);
    return AamPill(label: m.label, color: m.color, icon: m.icon);
  }
}

/// Cambia el estado y avisa el resultado.
Future<void> changeNoticeStatus(BuildContext context, AamController controller, Notice n, String status) async {
  try {
    await controller.setNoticeStatus(n, status);
    if (context.mounted) {
      final label = NoticeStatusMeta.of(status).label;
      showAamSnack(
        context,
        switch (status) {
          'noted' => 'Aviso marcado "A tener en cuenta": aparece en Inicio.',
          'ignored' => 'Aviso ignorado: ya no aparece en notificaciones ni en Inicio.',
          'resolved' => 'Aviso resuelto.',
          _ => 'Aviso marcado como $label.',
        },
      );
    }
  } catch (e) {
    if (context.mounted) showAamSnack(context, e.toString(), isError: true);
  }
}

/// Botones para cambiar el estado de un aviso (el estado actual no se ofrece).
List<Widget> noticeStatusActions(BuildContext context, AamController controller, Notice n, {VoidCallback? onDone}) {
  final theme = AamThemeController.instance;
  Widget btn(NoticeStatusMeta m) => OutlinedButton.icon(
    onPressed: () async {
      onDone?.call();
      await changeNoticeStatus(context, controller, n, m.value);
    },
    style: OutlinedButton.styleFrom(
      foregroundColor: theme.tint(m.color),
      side: BorderSide(color: m.color.withValues(alpha: 0.6)),
      backgroundColor: m.color.withValues(alpha: 0.08),
    ),
    icon: Icon(m.icon, size: 18),
    label: Text(m.value == 'pending' ? 'Volver a pendiente' : m.label),
  );
  return [
    for (final m in [NoticeStatusMeta.ignored, NoticeStatusMeta.noted, NoticeStatusMeta.resolved, NoticeStatusMeta.pending])
      if (m.value != n.status && !(m.value == 'pending' && n.isPending)) btn(m),
  ];
}

/// Muestra un aviso completo (lo marca leído) con las acciones de estado.
Future<void> showNoticeDialog(BuildContext context, AamController controller, Notice n) async {
  final theme = AamThemeController.instance;
  if (!n.isRead) unawaited(controller.markNoticeRead(n).catchError((_) {}));
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Aviso de preceptor'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('El preceptor ${n.senderName} ha enviado un nuevo aviso', style: theme.uiText(size: 14, weight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(noticeDate(n.createdAt), style: theme.uiText(size: 12.5, color: theme.textSec)),
                NoticeStatusPill(status: n.status),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.border),
              ),
              child: SelectableText(n.message, style: theme.uiText(size: 14.5, height: 1.5)),
            ),
            const SizedBox(height: 16),
            Text('Marcar como', style: theme.uiText(size: 12.5, weight: FontWeight.w700, color: theme.textSec)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: noticeStatusActions(context, controller, n, onDone: () => Navigator.pop(ctx))),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
    ),
  );
}

/// Bandeja de avisos activos (pendientes y "A tener en cuenta"). Los resueltos e
/// ignorados ya no aparecen en las notificaciones.
Future<void> showNoticesInbox(BuildContext context, AamController controller) async {
  String filter = 'all';
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AnimatedBuilder(
        animation: controller,
        builder: (ctx, _) {
          final theme = AamThemeController.instance;
          final active = controller.activeNotices;
          final list = [for (final n in active) if (filter == 'all' || n.status == filter) n];
          Widget chip(String value, String label) => Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(label),
              selected: filter == value,
              onSelected: (_) => setState(() => filter = value),
            ),
          );
          return AlertDialog(
            title: const Text('Avisos de preceptores'),
            content: SizedBox(
              width: 620,
              height: 500,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        chip('all', 'Todos (${active.length})'),
                        for (final m in [NoticeStatusMeta.pending, NoticeStatusMeta.noted])
                          chip(m.value, '${m.label} (${active.where((n) => n.status == m.value).length})'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: list.isEmpty
                        ? Center(child: Text('No hay avisos pendientes ni a tener en cuenta.', style: theme.uiText(color: theme.textSec)))
                        : ListView.separated(
                            itemCount: list.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final n = list[i];
                              final m = NoticeStatusMeta.of(n.status);
                              return Material(
                                color: m.color.withValues(alpha: n.isNoted ? 0.14 : 0.06),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(color: m.color.withValues(alpha: 0.45)),
                                ),
                                child: ListTile(
                                  leading: Icon(m.icon, color: theme.tint(m.color)),
                                  title: Text(n.senderName, style: theme.uiText(size: 14, weight: FontWeight.w700)),
                                  subtitle: Text(
                                    n.message,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.uiText(size: 12.5, color: theme.textSec),
                                  ),
                                  trailing: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(noticeDate(n.createdAt), style: theme.uiText(size: 11.5, color: theme.textSec)),
                                      const SizedBox(height: 4),
                                      Text(m.label, style: theme.uiText(size: 11.5, weight: FontWeight.w700, color: theme.tint(m.color))),
                                    ],
                                  ),
                                  onTap: () => showNoticeDialog(ctx, controller, n),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
          );
        },
      ),
    ),
  );
}

/// Sección de Inicio: avisos "A tener en cuenta" (destacados en amarillo) y los
/// pendientes de revisión. Los ignorados y resueltos no se muestran.
class HomeNoticesSection extends StatelessWidget {
  const HomeNoticesSection({super.key, required this.controller});
  final AamController controller;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final noted = controller.notedNotices;
    final pending = controller.pendingNotices;
    if (noted.isEmpty && pending.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (noted.isNotEmpty) ...[
          Text('Avisos a tener en cuenta', style: theme.displayText(size: 24)),
          const SizedBox(height: 12),
          for (final n in noted) ...[_NotedNoticeCard(controller: controller, notice: n), const SizedBox(height: 12)],
        ],
        if (pending.isNotEmpty) ...[
          if (noted.isNotEmpty) const SizedBox(height: 8),
          AamCard(
            accent: AamColors.info,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Avisos pendientes de revisión (${pending.length})', style: theme.uiText(size: 16, weight: FontWeight.w700)),
                const SizedBox(height: 10),
                for (final n in pending.take(5))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(NoticeStatusMeta.pending.icon, color: theme.tint(AamColors.info)),
                    title: Text('El preceptor ${n.senderName} ha enviado un nuevo aviso', style: theme.uiText(size: 13.5, weight: FontWeight.w600)),
                    subtitle: Text(
                      '${noticeDate(n.createdAt)} · ${n.message}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.uiText(size: 12.5, color: theme.textSec),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => showNoticeDialog(context, controller, n),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}

class _NotedNoticeCard extends StatelessWidget {
  const _NotedNoticeCard({required this.controller, required this.notice});
  final AamController controller;
  final Notice notice;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final n = notice;
    const yellow = AamColors.gold;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: yellow.withValues(alpha: theme.isDark ? 0.16 : 0.22),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: yellow.withValues(alpha: 0.85), width: 1.5),
        boxShadow: [BoxShadow(color: yellow.withValues(alpha: 0.18), blurRadius: 20, spreadRadius: -4)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.push_pin_rounded, color: theme.tint(yellow)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(n.senderName, style: theme.uiText(size: 15, weight: FontWeight.w700)),
                    Text(noticeDate(n.createdAt), style: theme.uiText(size: 12.5, color: theme.textSec)),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Cambiar estado',
                onSelected: (v) => changeNoticeStatus(context, controller, n, v),
                itemBuilder: (_) => [
                  for (final m in NoticeStatusMeta.all)
                    if (m.value != n.status)
                      PopupMenuItem(
                        value: m.value,
                        child: Row(
                          children: [
                            Icon(m.icon, size: 18, color: theme.tint(m.color)),
                            const SizedBox(width: 10),
                            Flexible(child: Text(m.value == 'pending' ? 'Volver a pendiente' : m.label)),
                          ],
                        ),
                      ),
                ],
                child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.more_vert_rounded)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SelectableText(n.message, style: theme.uiText(size: 14.5, height: 1.5)),
        ],
      ),
    );
  }
}

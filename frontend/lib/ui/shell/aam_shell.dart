import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/preceptor_models.dart';
import '../../state/aam_controller.dart';
import '../panels/accounts_panel.dart';
import '../panels/attendance_panel.dart';
import '../panels/control_center_panel.dart';
import '../panels/settings_panel.dart';
import '../panels/students_courses_panel.dart';
import '../panels/totems_panel.dart';

/// Iniciales para avatares: "Dirección" -> "DI", "Ana Pérez" -> "AP".
String aamInitials(String? name) {
  final parts = (name ?? '').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return 'A';
  if (parts.length == 1) {
    final p = parts.first;
    return (p.length >= 2 ? p.substring(0, 2) : p).toUpperCase();
  }
  return (parts[0][0] + parts[1][0]).toUpperCase();
}

class AamShell extends StatelessWidget {
  const AamShell({super.key, required this.controller});

  final AamController controller;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 960;

    return AamBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        drawer: wide
            ? null
            : Drawer(
                backgroundColor: AamThemeController.instance.bg,
                child: _Sidebar(controller: controller, inDrawer: true),
              ),
        body: Row(
          children: [
            if (wide)
              SizedBox(
                width: kAamSidebarWidth,
                child: _Sidebar(controller: controller, inDrawer: false),
              ),
            Expanded(
              child: Column(
                children: [
                  _Topbar(controller: controller, showMenuButton: !wide),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      // Arriba y a todo el alto (el default centra el panel).
                      layoutBuilder: (current, previous) =>
                          Stack(fit: StackFit.expand, alignment: Alignment.topCenter, children: [...previous, ?current]),
                      child: KeyedSubtree(key: ValueKey(controller.activeSection), child: _buildPanel()),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPanel() {
    return switch (controller.activeSection) {
      AamNavSection.controlCenter => ControlCenterPanel(controller: controller),
      AamNavSection.totems => TotemsPanel(controller: controller),
      AamNavSection.attendance => AttendancePanel(controller: controller),
      AamNavSection.studentsCourses => StudentsCoursesPanel(controller: controller),
      AamNavSection.accounts => AccountsPanel(controller: controller),
      AamNavSection.settings => SettingsPanel(controller: controller),
    };
  }
}

class _NavItem {
  const _NavItem(this.section, this.label, this.icon);
  final AamNavSection section;
  final String label;
  final IconData icon;
}

const _navItems = [
  _NavItem(AamNavSection.controlCenter, 'Inicio', Icons.home_outlined),
  _NavItem(AamNavSection.totems, 'Tótems', Icons.sensors_rounded),
  _NavItem(AamNavSection.attendance, 'Asistencia', Icons.fact_check_outlined),
  _NavItem(AamNavSection.studentsCourses, 'Alumnos y cursos', Icons.school_outlined),
  _NavItem(AamNavSection.accounts, 'Cuentas', Icons.manage_accounts_outlined),
  _NavItem(AamNavSection.settings, 'Ajustes', Icons.settings_outlined),
];

/// Secciones visibles para el usuario actual (Cuentas es solo para dirección).
List<_NavItem> _visibleNavItems(AamController c) => [
  for (final i in _navItems)
    if (i.section != AamNavSection.accounts || c.isAdmin) i,
];

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.controller, required this.inDrawer});
  final AamController controller;
  final bool inDrawer;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final onlineCount = controller.totems.where((t) => t.online).length;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [theme.sidebarTop, theme.sidebarBottom],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        border: Border(right: BorderSide(color: theme.sidebarBorder)),
      ),
      child: Column(
        children: [
          // Logo centrado respecto del menú.
          Container(
            height: kAamHeaderHeight + 16,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            alignment: Alignment.center,
            child: const AamBrandMark(size: 58),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              children: [
                for (final item in _visibleNavItems(controller)) ...[
                  _SidebarTile(
                    label: item.label,
                    icon: item.icon,
                    selected: controller.activeSection == item.section,
                    badge: item.section == AamNavSection.totems ? '$onlineCount/${controller.totems.length}' : null,
                    badgeColor: AamColors.teal,
                    onTap: () {
                      controller.setSection(item.section);
                      if (inDrawer) Navigator.of(context).pop();
                    },
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.sidebarHover,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: theme.sidebarBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AamLiveDot(active: controller.sseConnected),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              controller.sseConnected ? 'SSE en tiempo real' : 'Sincronización HTTP',
                              style: theme.uiText(size: 12.5, weight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Portal cautivo del lector: WiFi AAM-Setup (192.168.4.1)',
                        style: theme.monoText(size: 11, color: theme.textSec).copyWith(height: 1.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.initials, this.size = 44, this.filled = false});
  final String initials;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: filled
            ? const LinearGradient(
                colors: [Color(0xFFB9C3F5), Color(0xFF8D9BE6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: filled ? null : theme.surface,
        border: Border.all(color: filled ? Colors.white.withValues(alpha: 0.5) : theme.border, width: 1.5),
        boxShadow: filled ? [BoxShadow(color: AamColors.primaryLight.withValues(alpha: 0.4), blurRadius: 16)] : null,
      ),
      child: Text(
        initials,
        style: theme.uiText(size: size * 0.34, weight: FontWeight.w700, color: filled ? Colors.white : theme.text),
      ),
    );
  }
}

class _SidebarTile extends StatefulWidget {
  const _SidebarTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.badge,
    this.badgeColor = AamColors.teal,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;
  final Color badgeColor;

  @override
  State<_SidebarTile> createState() => _SidebarTileState();
}

class _SidebarTileState extends State<_SidebarTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final selected = widget.selected;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
          decoration: BoxDecoration(
            gradient: selected ? AamColors.brandGradient : null,
            color: selected ? null : (_hover ? theme.sidebarHover : Colors.transparent),
            borderRadius: BorderRadius.circular(14),
            border: selected ? Border.all(color: Colors.white.withValues(alpha: 0.18)) : null,
            boxShadow: selected
                ? [BoxShadow(color: AamColors.primary.withValues(alpha: 0.5), blurRadius: 20, offset: const Offset(0, 6))]
                : null,
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 24, color: selected ? Colors.white : theme.text.withValues(alpha: 0.9)),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  widget.label,
                  style: theme.uiText(
                    size: 15,
                    weight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? Colors.white : theme.text.withValues(alpha: 0.9),
                  ),
                ),
              ),
              if (widget.badge != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.22)
                        : widget.badgeColor.withValues(alpha: theme.isDark ? 0.18 : 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    widget.badge!,
                    style: theme.monoText(
                      size: 10.5,
                      weight: FontWeight.w700,
                      color: selected ? Colors.white : theme.tint(widget.badgeColor),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Topbar extends StatelessWidget {
  const _Topbar({required this.controller, required this.showMenuButton});
  final AamController controller;
  final bool showMenuButton;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final pairingTotems = controller.totems.where((t) => t.isPairing).toList();
    final narrow = MediaQuery.sizeOf(context).width < 700;

    return Container(
      height: kAamHeaderHeight,
      padding: EdgeInsets.fromLTRB(showMenuButton ? 12 : 40, 18, 28, 0),
      child: Row(
        children: [
          if (showMenuButton) ...[
            IconButton(
              icon: Icon(Icons.menu_rounded, color: theme.text),
              onPressed: () => Scaffold.of(context).openDrawer(),
            ),
            const SizedBox(width: 4),
            const AamBrandMark(size: 36),
          ],
          const Spacer(),
          if (pairingTotems.isNotEmpty && !narrow) ...[
            InkWell(
              onTap: () => controller.setSection(AamNavSection.totems),
              borderRadius: BorderRadius.circular(20),
              child: AamPill(
                label: 'Vinculando: ${pairingTotems.first.name} (${pairingTotems.first.formattedTimer})',
                color: AamColors.cyan,
                icon: Icons.nfc_rounded,
              ),
            ),
            const SizedBox(width: 14),
          ],
          if (!narrow && _SearchPill.hintFor(controller) != null) ...[
            _SearchPill(
              key: ValueKey('search-${controller.activeSection.name}-${controller.studentsCoursesTab}'),
              controller: controller,
            ),
            const SizedBox(width: 16),
          ],
          IconButton(
            tooltip: 'Actualizar datos',
            onPressed: controller.loadingData ? null : controller.refreshAll,
            icon: controller.loadingData
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(Icons.refresh_rounded, color: theme.text, size: 24),
          ),
          const SizedBox(width: 4),
          _NotificationsBell(controller: controller),
          const SizedBox(width: 14),
          PopupMenuButton<String>(
            tooltip: 'Cuenta',
            offset: const Offset(0, 56),
            onSelected: (v) {
              switch (v) {
                case 'logout':
                  controller.logout();
                case 'theme_dark':
                  controller.setAdminLightMode(false);
                case 'theme_light':
                  controller.setAdminLightMode(true);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem<String>(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(controller.currentUser?.fullName ?? '', style: theme.uiText(size: 14, weight: FontWeight.w600)),
                    Text(controller.currentUser?.email ?? '', style: theme.uiText(size: 12, color: theme.textSec)),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem<String>(
                enabled: false,
                height: 28,
                child: Text('TEMA', style: theme.monoText(size: 11, color: theme.textMuted, letterSpacing: 1)),
              ),
              _themeItem('theme_dark', Icons.dark_mode_outlined, 'Modo oscuro', theme.isDark),
              _themeItem('theme_light', Icons.light_mode_outlined, 'Modo claro', !theme.isDark),
              const PopupMenuDivider(),
              PopupMenuItem<String>(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout_rounded, size: 18, color: theme.textSec),
                    const SizedBox(width: 10),
                    const Text('Cerrar sesión'),
                  ],
                ),
              ),
            ],
            child: _Avatar(initials: aamInitials(controller.currentUser?.fullName), size: 50, filled: true),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _themeItem(String value, IconData icon, String label, bool active) {
    final theme = AamThemeController.instance;
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 18, color: active ? theme.accent : theme.textSec),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label, style: theme.uiText(size: 13.5, weight: active ? FontWeight.w700 : FontWeight.w500)),
          ),
          if (active) Icon(Icons.check_rounded, size: 18, color: theme.accent),
        ],
      ),
    );
  }
}

/// Lupa de la barra superior: filtra los datos de la sección actual (no navega).
/// Solo aparece en las secciones que la necesitan; Cuentas y Asistencia tienen su
/// propia búsqueda dentro de la sección.
class _SearchPill extends StatefulWidget {
  const _SearchPill({super.key, required this.controller});
  final AamController controller;

  /// Texto de ayuda según la sección; null = la sección no usa esta lupa.
  static String? hintFor(AamController c) => switch (c.activeSection) {
    AamNavSection.totems => 'Buscar tótem o ubicación…',
    AamNavSection.studentsCourses => c.studentsCoursesTab == 0 ? 'Buscar alumno, DNI o curso…' : 'Buscar curso…',
    _ => null,
  };

  @override
  State<_SearchPill> createState() => _SearchPillState();
}

class _SearchPillState extends State<_SearchPill> {
  late final TextEditingController _text = TextEditingController(text: widget.controller.searchQuery);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(30),
      borderSide: BorderSide(color: theme.border),
    );
    return SizedBox(
      width: 300,
      child: TextField(
        controller: _text,
        onChanged: (v) {
          widget.controller.setSearchQuery(v);
          setState(() {});
        },
        style: theme.uiText(size: 14),
        decoration: InputDecoration(
          hintText: _SearchPill.hintFor(widget.controller),
          isDense: true,
          fillColor: theme.isDark ? Colors.white.withValues(alpha: 0.08) : Colors.white.withValues(alpha: 0.85),
          prefixIcon: Icon(Icons.search_rounded, color: theme.text, size: 22),
          suffixIcon: _text.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Limpiar búsqueda',
                  icon: Icon(Icons.close_rounded, size: 18, color: theme.textSec),
                  onPressed: () {
                    _text.clear();
                    widget.controller.setSearchQuery('');
                    setState(() {});
                  },
                ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
          border: border,
          enabledBorder: border,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(30),
            borderSide: BorderSide(color: theme.accent, width: 1.3),
          ),
        ),
      ),
    );
  }
}

/// Campana con alertas reales: avisos de preceptores, sincronización y tótems.
class _NotificationsBell extends StatelessWidget {
  const _NotificationsBell({required this.controller});
  final AamController controller;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final pairing = controller.totems.where((t) => t.isPairing).toList();
    final offline = controller.totems.where((t) => !t.online).toList();
    final unread = controller.notices.where((n) => !n.isRead).toList();
    final alerts = unread.length + pairing.length + offline.length + (controller.sseConnected ? 0 : 1);

    return PopupMenuButton<String>(
      tooltip: 'Notificaciones',
      offset: const Offset(0, 52),
      onSelected: (v) {
        if (v.startsWith('notice:')) {
          final n = controller.notices.firstWhere((x) => x.id == v.substring(7));
          showNoticeDialog(context, controller, n);
        } else if (v == 'notices:all') {
          showNoticesInbox(context, controller);
        } else if (v.startsWith('nav:')) {
          controller.setSection(AamNavSection.values.byName(v.substring(4)));
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(enabled: false, child: Text('Notificaciones', style: theme.displayText(size: 20))),
        if (alerts == 0)
          PopupMenuItem<String>(
            enabled: false,
            child: Text('Todo en orden.', style: theme.uiText(size: 13, color: theme.textSec)),
          ),
        for (final n in unread.take(5))
          _alert(
            Icons.campaign_rounded,
            AamColors.gold,
            'El preceptor ${n.senderName} ha enviado un nuevo aviso',
            'notice:${n.id}',
          ),
        if (!controller.sseConnected)
          _alert(Icons.bolt_rounded, AamColors.warning, 'Sin SSE: sincronizando por HTTP', 'nav:controlCenter'),
        for (final t in pairing)
          _alert(Icons.nfc_rounded, AamColors.cyan, '${t.name} en vinculación (${t.formattedTimer})', 'nav:totems'),
        for (final t in offline) _alert(Icons.wifi_off_rounded, AamColors.danger, '${t.name} sin conexión', 'nav:totems'),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'notices:all',
          child: Row(
            children: [
              Icon(Icons.inbox_outlined, size: 18, color: theme.textSec),
              const SizedBox(width: 10),
              Flexible(child: Text('Ver todos los avisos (${controller.notices.length})', style: theme.uiText(size: 13))),
            ],
          ),
        ),
      ],
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(Icons.notifications_none_rounded, color: theme.text, size: 28),
          ),
          if (unread.isNotEmpty)
            Positioned(
              right: 2,
              top: 2,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AamColors.pink,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: theme.bg, width: 1.5),
                ),
                child: Text(
                  '${unread.length}',
                  style: theme.uiText(size: 10.5, weight: FontWeight.w800, color: Colors.white),
                ),
              ),
            )
          else if (alerts > 0)
            Positioned(
              right: 6,
              top: 6,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: AamColors.pink,
                  shape: BoxShape.circle,
                  border: Border.all(color: theme.bg, width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _alert(IconData icon, Color color, String text, String value) {
    final theme = AamThemeController.instance;
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 18, color: theme.tint(color)),
          const SizedBox(width: 10),
          Flexible(child: Text(text, style: theme.uiText(size: 13))),
        ],
      ),
    );
  }
}

String _noticeDate(DateTime d) {
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.day)}/${two(l.month)}/${l.year} ${two(l.hour)}:${two(l.minute)}';
}

/// Muestra un aviso completo y lo marca como leído.
Future<void> showNoticeDialog(BuildContext context, AamController controller, Notice n) async {
  final theme = AamThemeController.instance;
  unawaited(controller.markNoticeRead(n).catchError((_) {}));
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Aviso de preceptor'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'El preceptor ${n.senderName} ha enviado un nuevo aviso',
              style: theme.uiText(size: 14, weight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(_noticeDate(n.createdAt), style: theme.uiText(size: 12.5, color: theme.textSec)),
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
          ],
        ),
      ),
      actions: [ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
    ),
  );
}

/// Bandeja con todos los avisos recibidos (leídos y sin leer).
Future<void> showNoticesInbox(BuildContext context, AamController controller) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => AnimatedBuilder(
      animation: controller,
      builder: (ctx, _) {
        final theme = AamThemeController.instance;
        final list = controller.notices;
        return AlertDialog(
          title: const Text('Avisos de preceptores'),
          content: SizedBox(
            width: 560,
            height: 460,
            child: list.isEmpty
                ? Center(
                    child: Text('Todavía no llegaron avisos.', style: theme.uiText(color: theme.textSec)),
                  )
                : ListView.separated(
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final n = list[i];
                      return Material(
                        color: n.isRead ? theme.surface : AamColors.gold.withValues(alpha: 0.12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: n.isRead ? theme.border : AamColors.gold.withValues(alpha: 0.5)),
                        ),
                        child: ListTile(
                          leading: Icon(
                            n.isRead ? Icons.drafts_outlined : Icons.mark_email_unread_outlined,
                            color: n.isRead ? theme.textSec : theme.tint(AamColors.gold),
                          ),
                          title: Text(
                            n.senderName,
                            style: theme.uiText(size: 14, weight: n.isRead ? FontWeight.w500 : FontWeight.w700),
                          ),
                          subtitle: Text(
                            n.message,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.uiText(size: 12.5, color: theme.textSec),
                          ),
                          trailing: Text(_noticeDate(n.createdAt), style: theme.uiText(size: 11.5, color: theme.textSec)),
                          onTap: () => showNoticeDialog(ctx, controller, n),
                        ),
                      );
                    },
                  ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
        );
      },
    ),
  );
}

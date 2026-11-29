import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/services/device_tools.dart';
import '../../state/aam_controller.dart';
import '../shared/notice_widgets.dart';
import '../shared/account_avatar.dart';
import '../panels/accounts_panel.dart';
import '../panels/attendance_panel.dart';
import '../panels/control_center_panel.dart';
import '../panels/settings_panel.dart';
import '../panels/students_courses_panel.dart';
import '../panels/totems_panel.dart';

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
                case 'photo':
                  _changeMyPhoto(context);
                case 'logout':
                  controller.logout();
                case 'theme_dark':
                  controller.setLightMode(false);
                case 'theme_light':
                  controller.setLightMode(true);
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
              PopupMenuItem<String>(
                value: 'photo',
                child: Row(
                  children: [
                    Icon(Icons.photo_camera_outlined, size: 18, color: theme.textSec),
                    const SizedBox(width: 10),
                    const Flexible(child: Text('Cambiar foto de perfil')),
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
                    const Flexible(child: Text('Cerrar sesión')),
                  ],
                ),
              ),
            ],
            child: AccountAvatar(
              controller: controller,
              accountId: controller.currentUser?.id ?? '',
              name: controller.currentUser?.fullName ?? '',
              size: 50,
            ),
          ),
        ],
      ),
    );
  }

  /// Dirección sube o cambia su foto de perfil (mismo almacenamiento que los preceptores).
  Future<void> _changeMyPhoto(BuildContext context) async {
    final f = await pickFile(accept: 'image/jpeg,image/png,image/webp');
    if (f == null) return;
    if (f.bytes.length > 2 * 1024 * 1024) {
      if (context.mounted) showAamSnack(context, 'La foto supera los 2 MB. Elegí una más liviana.', isError: true);
      return;
    }
    try {
      await controller.updateMyAvatar(f.bytes, f.mimeType.isEmpty ? 'image/jpeg' : f.mimeType);
      if (context.mounted) showAamSnack(context, 'Foto de perfil actualizada.');
    } catch (e) {
      if (context.mounted) showAamSnack(context, e.toString(), isError: true);
    }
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

/// Campana con alertas reales: avisos pendientes de preceptores, sincronización y tótems.
class _NotificationsBell extends StatelessWidget {
  const _NotificationsBell({required this.controller});
  final AamController controller;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final offline = controller.totems.where((t) => !t.online).toList();
    final unread = controller.pendingNotices;
    final alerts = unread.length + offline.length + (controller.sseConnected ? 0 : 1);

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
        for (final t in offline) _alert(Icons.wifi_off_rounded, AamColors.danger, '${t.name} sin conexión', 'nav:totems'),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'notices:all',
          child: Row(
            children: [
              Icon(Icons.inbox_outlined, size: 18, color: theme.textSec),
              const SizedBox(width: 10),
              Flexible(child: Text('Ver todos los avisos (${controller.activeNotices.length})', style: theme.uiText(size: 13))),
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

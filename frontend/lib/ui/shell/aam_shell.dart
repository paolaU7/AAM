import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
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
                backgroundColor: AamColors.night,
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
    final user = controller.currentUser;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xF00A1230), Color(0xE60C1535)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        border: Border(right: BorderSide(color: AamColors.sidebarBorder)),
      ),
      child: Column(
        children: [
          Container(
            height: kAamHeaderHeight + 16,
            padding: const EdgeInsets.symmetric(horizontal: 30),
            alignment: Alignment.centerLeft,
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
                    color: AamColors.sidebarHover,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AamColors.sidebarBorder),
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
                        style: theme.monoText(size: 11, color: AamColors.darkTextSec).copyWith(height: 1.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(26, 12, 14, 26),
            child: Row(
              children: [
                _Avatar(initials: aamInitials(user?.fullName), size: 54),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.fullName ?? '',
                        style: theme.uiText(size: 14, weight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user?.email ?? '',
                        style: theme.uiText(size: 12, color: AamColors.darkTextSec),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar sesión',
                  onPressed: controller.logout,
                  icon: const Icon(Icons.logout_rounded, size: 18, color: AamColors.darkTextSec),
                ),
              ],
            ),
          ),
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
        color: filled ? null : Colors.white.withValues(alpha: 0.04),
        border: Border.all(color: Colors.white.withValues(alpha: filled ? 0.5 : 0.55), width: 1.5),
        boxShadow: filled ? [BoxShadow(color: AamColors.primaryLight.withValues(alpha: 0.4), blurRadius: 16)] : null,
      ),
      child: Text(
        initials,
        style: theme.uiText(size: size * 0.34, weight: FontWeight.w700, color: Colors.white),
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
            color: selected ? null : (_hover ? AamColors.sidebarHover : Colors.transparent),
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
                    color: selected ? Colors.white.withValues(alpha: 0.22) : widget.badgeColor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    widget.badge!,
                    style: theme.monoText(
                      size: 10.5,
                      weight: FontWeight.w700,
                      color: selected ? Colors.white : widget.badgeColor,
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
          if (!narrow) ...[_SearchPill(controller: controller), const SizedBox(width: 16)],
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
              if (v == 'logout') controller.logout();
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
}

/// Buscador en píldora: salta rápido a cualquier sección de la consola.
class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.controller});
  final AamController controller;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return SizedBox(
      width: 280,
      child: Autocomplete<_NavItem>(
        displayStringForOption: (o) => o.label,
        optionsBuilder: (value) {
          final q = value.text.trim().toLowerCase();
          if (q.isEmpty) return const Iterable<_NavItem>.empty();
          return _visibleNavItems(controller).where((n) => n.label.toLowerCase().contains(q));
        },
        onSelected: (item) {
          controller.setSection(item.section);
          FocusManager.instance.primaryFocus?.unfocus();
        },
        fieldViewBuilder: (context, textCtrl, focus, onSubmit) {
          return TextField(
            controller: textCtrl,
            focusNode: focus,
            onSubmitted: (_) {
              onSubmit();
              textCtrl.clear();
            },
            style: theme.uiText(size: 14),
            decoration: InputDecoration(
              hintText: 'Buscar...',
              isDense: true,
              fillColor: Colors.white.withValues(alpha: 0.08),
              prefixIcon: Icon(Icons.search_rounded, color: theme.text, size: 22),
              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: BorderSide(color: theme.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: BorderSide(color: theme.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: const BorderSide(color: AamColors.primaryLight, width: 1.3),
              ),
            ),
          );
        },
        optionsViewBuilder: (context, onSelected, options) {
          return Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Material(
                color: AamColors.dialogBg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: theme.border),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280, maxHeight: 260),
                  child: ListView(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    shrinkWrap: true,
                    children: [
                      for (final o in options)
                        ListTile(
                          dense: true,
                          leading: Icon(o.icon, size: 20, color: theme.textSec),
                          title: Text(o.label, style: theme.uiText(size: 14)),
                          onTap: () => onSelected(o),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Campana con alertas reales: estado de sincronización y tótems vinculando.
class _NotificationsBell extends StatelessWidget {
  const _NotificationsBell({required this.controller});
  final AamController controller;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final pairing = controller.totems.where((t) => t.isPairing).toList();
    final offline = controller.totems.where((t) => !t.online).toList();
    final alerts = pairing.length + offline.length + (controller.sseConnected ? 0 : 1);

    return PopupMenuButton<AamNavSection>(
      tooltip: 'Notificaciones',
      offset: const Offset(0, 52),
      onSelected: controller.setSection,
      itemBuilder: (_) => [
        PopupMenuItem<AamNavSection>(enabled: false, child: Text('Notificaciones', style: theme.displayText(size: 20))),
        if (alerts == 0)
          PopupMenuItem<AamNavSection>(
            enabled: false,
            child: Text('Todo en orden.', style: theme.uiText(size: 13, color: theme.textSec)),
          ),
        if (!controller.sseConnected)
          _alert(Icons.bolt_rounded, AamColors.warning, 'Sin SSE: sincronizando por HTTP', AamNavSection.controlCenter),
        for (final t in pairing)
          _alert(
            Icons.nfc_rounded,
            AamColors.cyan,
            '${t.name} en vinculación (${t.formattedTimer})',
            AamNavSection.totems,
          ),
        for (final t in offline) _alert(Icons.wifi_off_rounded, AamColors.danger, '${t.name} sin conexión', AamNavSection.totems),
      ],
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(Icons.notifications_none_rounded, color: theme.text, size: 28),
          ),
          if (alerts > 0)
            Positioned(
              right: 6,
              top: 6,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: AamColors.pink,
                  shape: BoxShape.circle,
                  border: Border.all(color: AamColors.night, width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  PopupMenuItem<AamNavSection> _alert(IconData icon, Color color, String text, AamNavSection target) {
    final theme = AamThemeController.instance;
    return PopupMenuItem<AamNavSection>(
      value: target,
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Flexible(child: Text(text, style: theme.uiText(size: 13))),
        ],
      ),
    );
  }
}

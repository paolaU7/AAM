import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../state/aam_controller.dart';
import '../panels/attendance_panel.dart';
import '../panels/control_center_panel.dart';
import '../panels/directory_settings_panel.dart';
import '../panels/pairing_workbench_panel.dart';
import '../panels/totems_panel.dart';

class AamShell extends StatelessWidget {
  const AamShell({super.key, required this.controller});

  final AamController controller;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final wide = MediaQuery.sizeOf(context).width >= 960;

    return Scaffold(
      backgroundColor: theme.bg,
      drawer: wide ? null : Drawer(backgroundColor: AamColors.sidebarBg, child: _Sidebar(controller: controller, inDrawer: true)),
      body: Row(
        children: [
          if (wide) SizedBox(width: kAamSidebarWidth, child: _Sidebar(controller: controller, inDrawer: false)),
          Expanded(
            child: Column(
              children: [
                _Topbar(controller: controller, showMenuButton: !wide),
                Expanded(
                  child: _buildPanel(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPanel() {
    return switch (controller.activeSection) {
      AamNavSection.controlCenter => ControlCenterPanel(controller: controller),
      AamNavSection.pairingWorkbench => PairingWorkbenchPanel(controller: controller),
      AamNavSection.totems => TotemsPanel(controller: controller),
      AamNavSection.attendance => AttendancePanel(controller: controller),
      AamNavSection.directorySettings => DirectorySettingsPanel(controller: controller),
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
  _NavItem(AamNavSection.controlCenter, 'Centro de Control', Icons.space_dashboard_outlined),
  _NavItem(AamNavSection.pairingWorkbench, 'Web de Vinculación', Icons.nfc_rounded),
  _NavItem(AamNavSection.totems, 'Tótems ESP32', Icons.sensors_rounded),
  _NavItem(AamNavSection.attendance, 'Asistencia', Icons.fact_check_outlined),
  _NavItem(AamNavSection.directorySettings, 'Alumnos y Ajustes', Icons.tune_rounded),
];

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.controller, required this.inDrawer});
  final AamController controller;
  final bool inDrawer;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final pairingCount = controller.totems.where((t) => t.isPairing).length;
    final onlineCount = controller.totems.where((t) => t.online).length;

    return Container(
      color: AamColors.sidebarBg,
      child: Column(
        children: [
          Container(
            height: kAamHeaderHeight,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AamColors.sidebarBorder)),
            ),
            alignment: Alignment.centerLeft,
            child: const AamBrandMark(size: 34, darkSurface: true),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Text(
                    'OPERACIÓN',
                    style: theme.monoText(size: 10.5, color: AamColors.darkTextSec, letterSpacing: 1.2),
                  ),
                ),
                const SizedBox(height: 4),
                for (final item in _navItems) ...[
                  _SidebarTile(
                    label: item.label,
                    icon: item.icon,
                    selected: controller.activeSection == item.section,
                    badge: item.section == AamNavSection.pairingWorkbench && pairingCount > 0
                        ? '$pairingCount'
                        : item.section == AamNavSection.totems
                            ? '$onlineCount/${controller.totems.length}'
                            : null,
                    badgeColor: item.section == AamNavSection.pairingWorkbench ? AamColors.cyan : AamColors.emerald,
                    onTap: () {
                      controller.setSection(item.section);
                      if (inDrawer) Navigator.of(context).pop();
                    },
                  ),
                  const SizedBox(height: 4),
                ],
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AamColors.sidebarHover,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AamColors.sidebarBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AamLiveDot(active: controller.sseConnected),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              controller.sseConnected ? 'SSE en tiempo real' : 'Sincronización HTTP',
                              style: theme.uiText(size: 12, weight: FontWeight.w700, color: Colors.white),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Portal cautivo del lector: WiFi AAM-Setup (192.168.4.1)',
                        style: theme.uiText(size: 11.5, color: AamColors.darkTextSec, height: 1.35),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AamColors.sidebarBorder)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: AamColors.emerald.withValues(alpha: 0.25),
                  child: Text(
                    (controller.currentUser?.fullName ?? 'A').substring(0, 1).toUpperCase(),
                    style: theme.uiText(size: 14, weight: FontWeight.w800, color: AamColors.cyan),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        controller.currentUser?.fullName ?? '',
                        style: theme.uiText(size: 13, weight: FontWeight.w700, color: Colors.white),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        controller.currentUser?.email ?? '',
                        style: theme.uiText(size: 11, color: AamColors.darkTextSec),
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

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.badge,
    this.badgeColor = AamColors.emerald,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;
  final Color badgeColor;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            gradient: selected ? AamColors.brandGradient : null,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(icon, size: 19, color: selected ? Colors.white : AamColors.darkTextSec),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  label,
                  style: theme.uiText(
                    size: 13.5,
                    weight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? Colors.white : const Color(0xFFCBD5E1),
                  ),
                ),
              ),
              if (badge != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: selected ? Colors.white.withValues(alpha: 0.22) : badgeColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badge!,
                    style: theme.monoText(
                      size: 10.5,
                      weight: FontWeight.w700,
                      color: selected ? Colors.white : badgeColor,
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
    final title = switch (controller.activeSection) {
      AamNavSection.controlCenter => 'Centro de Control',
      AamNavSection.pairingWorkbench => 'Web de Vinculación NFC',
      AamNavSection.totems => 'Gestión de Tótems ESP32',
      AamNavSection.attendance => 'Monitor de Asistencia',
      AamNavSection.directorySettings => 'Alumnos, Cursos y Reglas',
    };
    final pairingTotems = controller.totems.where((t) => t.isPairing).toList();

    return Container(
      height: kAamHeaderHeight,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: theme.card,
        border: Border(bottom: BorderSide(color: theme.border)),
      ),
      child: Row(
        children: [
          if (showMenuButton) ...[
            IconButton(
              icon: Icon(Icons.menu_rounded, color: theme.text),
              onPressed: () => Scaffold.of(context).openDrawer(),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              title,
              style: theme.uiText(size: 17, weight: FontWeight.w800),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (pairingTotems.isNotEmpty) ...[
            InkWell(
              onTap: () => controller.setSection(AamNavSection.pairingWorkbench),
              borderRadius: BorderRadius.circular(20),
              child: AamPill(
                label: 'Vinculando: ${pairingTotems.first.name} (${pairingTotems.first.formattedTimer})',
                color: AamColors.cyan,
                icon: Icons.nfc_rounded,
              ),
            ),
            const SizedBox(width: 10),
          ],
          AamPill(
            label: controller.sseConnected ? 'SSE En vivo' : 'Auto-sync',
            color: controller.sseConnected ? AamColors.success : AamColors.warning,
            icon: Icons.bolt_rounded,
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Actualizar datos',
            onPressed: controller.loadingData ? null : controller.refreshAll,
            icon: controller.loadingData
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(Icons.refresh_rounded, color: theme.textSec),
          ),
          IconButton(
            tooltip: theme.isDark ? 'Cambiar a modo claro' : 'Cambiar a modo oscuro',
            onPressed: theme.toggle,
            icon: Icon(
              theme.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              color: theme.textSec,
            ),
          ),
        ],
      ),
    );
  }
}

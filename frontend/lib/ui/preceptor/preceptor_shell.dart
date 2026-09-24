import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/preceptor_models.dart';
import '../../state/aam_controller.dart';
import '../../state/preceptor_controller.dart';
import 'course_attendance_page.dart';
import 'course_students_page.dart';
import 'prec_common.dart';
import 'preceptor_settings_tab.dart';

/// Panel de preceptores (mobile-first): "Cursos" (pantalla principal) y
/// "Configuración", con navegación inferior para usar con el pulgar.
class PreceptorShell extends StatefulWidget {
  const PreceptorShell({super.key, required this.controller});

  final AamController controller;

  @override
  State<PreceptorShell> createState() => _PreceptorShellState();
}

class _PreceptorShellState extends State<PreceptorShell> {
  late final PreceptorController _prec = PreceptorController(widget.controller.api);
  // 0 = Cursos, 1 = Configuración. Vive en el controlador para no perderse al cambiar de tema.
  int get _tab => widget.controller.preceptorTab;
  void _setTab(int i) => widget.controller.setPreceptorTab(i);

  @override
  void initState() {
    super.initState();
    _prec.addListener(_onChange);
    _prec.load();
    _prec.loadProfile();
  }

  @override
  void dispose() {
    _prec.removeListener(_onChange);
    _prec.dispose();
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  String get _firstName {
    final n = (widget.controller.currentUser?.fullName ?? '').trim().split(RegExp(r'\s+')).first;
    return n.isEmpty ? 'equipo' : n;
  }

  Future<void> _openAttendance(PreceptorCourse c) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CourseAttendancePage(api: _prec.api, courseId: c.course.id, courseName: c.course.name),
      ),
    );
    _prec.load(); // los totales de la tarjeta se actualizan al volver
  }

  Future<void> _openStudents(PreceptorCourse c) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CourseStudentsPage(api: _prec.api, courseId: c.course.id, courseName: c.course.name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return AamBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          automaticallyImplyLeading: false,
          // Logo exactamente al centro, sin importar lo que haya a los costados.
          centerTitle: true,
          title: const AamBrandMark(size: 34),
          leadingWidth: 140,
          leading: _prec.linkingMode
              ? Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _setTab(1),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: AamPill(label: 'Vinculando', color: AamColors.cyan, icon: Icons.nfc_rounded),
                      ),
                    ),
                  ),
                )
              : null,
          actions: [
            PopupMenuButton<String>(
              tooltip: 'Cuenta',
              offset: const Offset(0, 52),
              onSelected: (v) {
                if (v == 'settings') _setTab(1);
                if (v == 'logout') widget.controller.logout();
              },
              itemBuilder: (_) => [
                PopupMenuItem<String>(
                  enabled: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.controller.currentUser?.fullName ?? '', style: theme.uiText(size: 14, weight: FontWeight.w600)),
                      Text('Preceptor', style: theme.uiText(size: 12, color: theme.textSec)),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem<String>(
                  value: 'settings',
                  child: Row(children: [Icon(Icons.settings_outlined, size: 18), SizedBox(width: 10), Text('Configuración')]),
                ),
                const PopupMenuItem<String>(
                  value: 'logout',
                  child: Row(children: [Icon(Icons.logout_rounded, size: 18), SizedBox(width: 10), Text('Cerrar sesión')]),
                ),
              ],
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: PrecAvatar(prec: _prec, fallbackName: widget.controller.currentUser?.fullName ?? ''),
              ),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: () async {
            await _prec.load();
            if (_tab == 1) await _prec.loadProfile();
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              PrecWidth(
                child: _tab == 0 ? _coursesTab(theme) : PreceptorSettingsTab(app: widget.controller, prec: _prec),
              ),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _setTab,
          backgroundColor: theme.navBar,
          indicatorColor: AamColors.primary.withValues(alpha: theme.isDark ? 0.55 : 0.22),
          height: 70,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.class_outlined), selectedIcon: Icon(Icons.class_rounded), label: 'Cursos'),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings_rounded),
              label: 'Configuración',
            ),
          ],
        ),
      ),
    );
  }

  Widget _loadingOrError() {
    if (_prec.error != null) {
      return PrecEmpty(
        icon: Icons.wifi_off_rounded,
        title: 'No se pudieron cargar tus cursos',
        message: _prec.error,
        action: OutlinedButton(onPressed: _prec.load, child: const Text('Reintentar')),
      );
    }
    return const Padding(
      padding: EdgeInsets.all(48),
      child: Center(child: CircularProgressIndicator()),
    );
  }

  Widget _coursesTab(AamThemeController theme) {
    final today = _prec.today.isEmpty ? ymd(DateTime.now()) : _prec.today;
    // Primero los cursos con clases hoy.
    final courses = [..._prec.courses]..sort((a, b) => (b.hasClassesToday ? 1 : 0) - (a.hasClassesToday ? 1 : 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Hola, $_firstName.', style: theme.displayText(size: 38)),
        const SizedBox(height: 4),
        Text(capitalize(longDate(today)), style: theme.uiText(size: 15, color: theme.text.withValues(alpha: 0.85))),
        const SizedBox(height: 20),
        if (!_prec.loadedOnce || (_prec.courses.isEmpty && _prec.error != null))
          _loadingOrError()
        else if (_prec.courses.isEmpty)
          const PrecEmpty(
            icon: Icons.class_outlined,
            title: 'Todavía no tenés cursos asignados',
            message: 'Pedile a dirección que te asigne tus cursos desde la sección Cuentas.',
          )
        else ...[
          Text('Mis cursos', style: theme.uiText(size: 14, weight: FontWeight.w700)),
          const SizedBox(height: 10),
          for (final c in courses) ...[
            _CourseCard(course: c, onAttendance: () => _openAttendance(c), onStudents: () => _openStudents(c)),
            const SizedBox(height: 12),
          ],
        ],
      ],
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({required this.course, required this.onAttendance, required this.onStudents});

  final PreceptorCourse course;
  final VoidCallback onAttendance;
  final VoidCallback onStudents;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final c = course;
    return AamCard(
      accent: c.hasClassesToday ? AamColors.sky : AamColors.violet,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AamIconBadge(icon: Icons.class_outlined, color: c.hasClassesToday ? AamColors.sky : AamColors.violet, size: 46),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.course.name, style: theme.displayText(size: 28)),
                    Text(
                      '${c.course.studentCount} alumnos · ${c.hasClassesToday ? 'hoy tiene clases' : 'hoy no tiene clases'}',
                      style: theme.uiText(size: 13, color: theme.textSec),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (c.hasClassesToday) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                _Count(label: 'Presentes', value: c.present, color: AamColors.success),
                _Count(label: 'Tarde', value: c.late, color: AamColors.warning),
                _Count(label: 'Ausentes', value: c.absent, color: AamColors.danger),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: onAttendance,
                    style: ElevatedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text('Asistencia'),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: onStudents,
                    style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                    icon: const Icon(Icons.people_outline_rounded),
                    label: const Text('Alumnos'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.label, required this.value, required this.color});
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Expanded(
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text('$value', style: theme.uiText(size: 18, weight: FontWeight.w800)),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: theme.uiText(size: 12, color: theme.textSec),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

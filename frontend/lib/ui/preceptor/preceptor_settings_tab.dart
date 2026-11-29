import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/aam_models.dart';
import '../../data/models/preceptor_models.dart';
import '../../data/services/device_tools.dart';
import '../../state/aam_controller.dart';
import '../../state/preceptor_controller.dart';
import 'bracelet_link.dart';
import 'prec_common.dart';

/// Configuración del preceptor: perfil, vinculación de pulseras y avisos a Dirección.
class PreceptorSettingsTab extends StatelessWidget {
  const PreceptorSettingsTab({super.key, required this.app, required this.prec});

  final AamController app;
  final PreceptorController prec;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Configuración', style: theme.displayText(size: 38)),
        const SizedBox(height: 4),
        Text(
          'Tus datos, la apariencia, la vinculación de pulseras y los avisos a Dirección.',
          style: theme.uiText(size: 14.5, color: theme.textSec),
        ),
        const SizedBox(height: 20),
        _ProfileCard(app: app, prec: prec),
        const SizedBox(height: 18),
        _AppearanceCard(app: app),
        const SizedBox(height: 18),
        _LinkingCard(prec: prec),
        const SizedBox(height: 18),
        _NoticesCard(prec: prec),
        const SizedBox(height: 22),
        OutlinedButton.icon(
          onPressed: app.logout,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            foregroundColor: AamColors.danger,
            side: BorderSide(color: AamColors.danger.withValues(alpha: 0.5)),
          ),
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Cerrar sesión'),
        ),
      ],
    );
  }
}

/// Estado del aviso tal como lo ve el preceptor.
Widget _noticePill(Notice n) => switch (n.status) {
  'noted' => const AamPill(label: 'En seguimiento', color: AamColors.gold, icon: Icons.push_pin_outlined),
  'resolved' => const AamPill(label: 'Resuelto', color: AamColors.success, icon: Icons.task_alt_rounded),
  'ignored' => const AamPill(label: 'Revisado', color: Color(0xFF8A94AD), icon: Icons.done_all_rounded),
  _ => n.isRead
      ? const AamPill(label: 'Leído por Dirección', color: AamColors.success, icon: Icons.done_all_rounded)
      : const AamPill(label: 'Enviado', color: AamColors.info, icon: Icons.done_rounded),
};

/// Modo oscuro / claro del preceptor (se guarda por cuenta).
class _AppearanceCard extends StatelessWidget {
  const _AppearanceCard({required this.app});
  final AamController app;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final light = app.lightMode;
    Widget option({required bool selected, required IconData icon, required String label, required VoidCallback onTap}) {
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
              decoration: BoxDecoration(
                color: selected ? AamColors.primary.withValues(alpha: theme.isDark ? 0.35 : 0.14) : theme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: selected ? theme.accent : theme.border, width: selected ? 1.6 : 1),
              ),
              child: Column(
                children: [
                  Icon(icon, color: selected ? theme.accent : theme.textSec),
                  const SizedBox(height: 6),
                  Text(label, style: theme.uiText(size: 13.5, weight: selected ? FontWeight.w700 : FontWeight.w500)),
                  const SizedBox(height: 2),
                  Text(
                    selected ? 'Activo' : ' ',
                    style: theme.uiText(size: 11.5, weight: FontWeight.w700, color: theme.accent),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return AamCard(
      accent: AamColors.violet,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(
            icon: light ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            color: AamColors.violet,
            title: 'Apariencia',
            subtitle: light ? 'Estás usando el modo claro.' : 'Estás usando el modo oscuro.',
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              option(
                selected: !light,
                icon: Icons.dark_mode_rounded,
                label: 'Modo oscuro',
                onTap: () => app.setLightMode(false),
              ),
              const SizedBox(width: 10),
              option(
                selected: light,
                icon: Icons.light_mode_rounded,
                label: 'Modo claro',
                onTap: () => app.setLightMode(true),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Encabezado de cada bloque de Configuración.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.color, required this.title, required this.subtitle});
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Row(
      children: [
        AamIconBadge(icon: icon, color: color, size: 42),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.uiText(size: 17, weight: FontWeight.w700)),
              Text(subtitle, style: theme.uiText(size: 12.5, color: theme.textSec)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Avatar del preceptor: su foto o sus iniciales.
class PrecAvatar extends StatelessWidget {
  const PrecAvatar({super.key, required this.prec, required this.fallbackName, this.radius = 20});
  final PreceptorController prec;
  final String fallbackName;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final name = (prec.profile?.fullName ?? fallbackName).trim();
    final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty ? '?' : (parts.first[0] + (parts.length > 1 ? parts[1][0] : '')).toUpperCase();
    final photo = prec.avatar;
    return CircleAvatar(
      radius: radius,
      backgroundColor: AamColors.primaryLight.withValues(alpha: 0.35),
      backgroundImage: photo == null ? null : MemoryImage(photo),
      child: photo == null
          ? Text(
              initials,
              style: theme.uiText(size: radius * 0.8, weight: FontWeight.w700, color: Colors.white),
            )
          : null,
    );
  }
}

// ---------------------------------------------------------------------------
// Perfil personal
// ---------------------------------------------------------------------------

class _ProfileCard extends StatefulWidget {
  const _ProfileCard({required this.app, required this.prec});
  final AamController app;
  final PreceptorController prec;

  @override
  State<_ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<_ProfileCard> {
  late final _name = TextEditingController(text: widget.prec.profile?.fullName ?? widget.app.currentUser?.fullName ?? '');
  bool _savingName = false;
  bool _savingPhoto = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _changePhoto() async {
    final f = await pickFile(accept: 'image/jpeg,image/png,image/webp');
    if (f == null) return;
    if (f.bytes.length > 2 * 1024 * 1024) {
      if (mounted) showAamSnack(context, 'La foto supera los 2 MB. Elegí una más liviana.', isError: true);
      return;
    }
    setState(() => _savingPhoto = true);
    try {
      await widget.prec.updateAvatar(f.bytes, f.mimeType.isEmpty ? 'image/jpeg' : f.mimeType);
      if (mounted) showAamSnack(context, 'Foto actualizada.');
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _savingPhoto = false);
    }
  }

  Future<void> _saveName() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      showAamSnack(context, 'Ingresá tu nombre y apellido.', isError: true);
      return;
    }
    setState(() => _savingName = true);
    try {
      await widget.prec.updateName(name);
      // El saludo y el menú usan el nombre del usuario en sesión.
      widget.app.updateCurrentUserName(name);
      if (mounted) showAamSnack(context, 'Nombre actualizado.');
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

  Future<void> _changePassword() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AamThemeController.instance.dialogBg,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => _PasswordSheet(prec: widget.prec),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return AamCard(
      accent: AamColors.sky,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionTitle(
            icon: Icons.person_outline_rounded,
            color: AamColors.sky,
            title: 'Perfil personal',
            subtitle: 'Tu foto, tu nombre y tu contraseña.',
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              PrecAvatar(prec: widget.prec, fallbackName: widget.app.currentUser?.fullName ?? '', radius: 36),
              const SizedBox(width: 16),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _savingPhoto ? null : _changePhoto,
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  icon: _savingPhoto
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.photo_camera_outlined),
                  label: Text(widget.prec.avatar == null ? 'Subir foto' : 'Cambiar foto'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nombre y apellido'),
          ),
          const SizedBox(height: 10),
          BigButton(label: 'Guardar nombre', icon: Icons.save_rounded, loading: _savingName, onPressed: _saveName),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _changePassword,
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            icon: const Icon(Icons.lock_outline_rounded),
            label: const Text('Cambiar contraseña'),
          ),
          if (widget.prec.profile != null) ...[
            const SizedBox(height: 10),
            Text(
              'Usuario para iniciar sesión: ${widget.prec.profile!.username}',
              style: theme.uiText(size: 12.5, color: theme.textSec),
            ),
          ],
        ],
      ),
    );
  }
}

class _PasswordSheet extends StatefulWidget {
  const _PasswordSheet({required this.prec});
  final PreceptorController prec;

  @override
  State<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends State<_PasswordSheet> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  bool _saving = false;
  bool _obscure = true;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_next.text.length < 8) {
      showAamSnack(context, 'La contraseña nueva debe tener al menos 8 caracteres.', isError: true);
      return;
    }
    if (_next.text != _repeat.text) {
      showAamSnack(context, 'Las contraseñas nuevas no coinciden.', isError: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.prec.api.changeMyPassword(_current.text, _next.text);
      if (mounted) {
        Navigator.pop(context);
        showAamSnack(context, 'Contraseña actualizada.');
      }
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    InputDecoration deco(String label) => InputDecoration(
      labelText: label,
      suffixIcon: IconButton(
        onPressed: () => setState(() => _obscure = !_obscure),
        icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Cambiar contraseña', style: theme.displayText(size: 26)),
          const SizedBox(height: 16),
          TextField(controller: _current, obscureText: _obscure, decoration: deco('Contraseña actual')),
          const SizedBox(height: 10),
          TextField(controller: _next, obscureText: _obscure, decoration: deco('Contraseña nueva (mínimo 8)')),
          const SizedBox(height: 10),
          TextField(controller: _repeat, obscureText: _obscure, decoration: deco('Repetir contraseña nueva')),
          const SizedBox(height: 18),
          BigButton(label: 'Guardar contraseña', icon: Icons.lock_reset_rounded, loading: _saving, onPressed: _save),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Vinculación SUBE - Alumno
// ---------------------------------------------------------------------------

class _LinkingCard extends StatefulWidget {
  const _LinkingCard({required this.prec});
  final PreceptorController prec;

  @override
  State<_LinkingCard> createState() => _LinkingCardState();
}

class _LinkingCardState extends State<_LinkingCard> {
  String? _courseId;
  List<Student>? _students;
  bool _onlyWithout = true;
  String _query = '';

  Future<void> _loadStudents() async {
    final id = _courseId;
    if (id == null) return;
    setState(() => _students = null);
    try {
      final list = await widget.prec.api.precCourseStudents(id);
      list.sort((a, b) => '${a.lastName} ${a.firstName}'.toLowerCase().compareTo('${b.lastName} ${b.firstName}'.toLowerCase()));
      if (mounted && _courseId == id) setState(() => _students = list);
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> _link(Student s) async {
    final ok = await linkBraceletFlow(context, widget.prec.api, studentId: s.id, studentName: '${s.firstName} ${s.lastName}');
    if (ok) await _loadStudents();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final prec = widget.prec;
    final active = prec.linkingMode;
    final courses = prec.courses;
    final visible = (_students ?? const <Student>[])
        .where((s) => (!_onlyWithout || !s.hasCard) && aamMatches(_query, [s.firstName, s.lastName, s.dni]))
        .toList();

    return AamCard(
      accent: active ? AamColors.cyan : AamColors.teal,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionTitle(
            icon: Icons.nfc_rounded,
            color: AamColors.cyan,
            title: 'Vinculación SUBE - Alumno',
            subtitle: 'Asociá una tarjeta o pulsera a cada alumno.',
          ),
          const SizedBox(height: 14),
          // Interruptor grande: deja claro si el modo está activo.
          Material(
            color: (active ? AamColors.cyan : theme.textSec).withValues(alpha: active ? 0.16 : 0.06),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: active ? AamColors.cyan.withValues(alpha: 0.7) : theme.border),
            ),
            child: SwitchListTile(
              value: active,
              onChanged: (v) {
                prec.setLinkingMode(v);
                if (!v) {
                  setState(() {
                    _courseId = null;
                    _students = null;
                  });
                }
              },
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              title: Text(
                active ? 'Modo vinculación ACTIVO' : 'Modo vinculación desactivado',
                style: theme.uiText(size: 15, weight: FontWeight.w700, color: active ? AamColors.cyan : theme.text),
              ),
              subtitle: Text(
                active ? 'Elegí un curso y tocá un alumno para vincularle su pulsera.' : 'Activalo para vincular pulseras.',
                style: theme.uiText(size: 12.5, color: theme.textSec),
              ),
            ),
          ),
          if (active) ...[
            const SizedBox(height: 14),
            if (courses.isEmpty)
              Text('No tenés cursos asignados.', style: theme.uiText(color: theme.textSec))
            else
              DropdownButtonFormField<String>(
                initialValue: _courseId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Curso'),
                items: [for (final c in courses) DropdownMenuItem(value: c.course.id, child: Text(c.course.name))],
                onChanged: (v) {
                  setState(() => _courseId = v);
                  _loadStudents();
                },
              ),
            if (_courseId != null) ...[
              const SizedBox(height: 10),
              TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(hintText: 'Buscar alumno', prefixIcon: Icon(Icons.search_rounded)),
              ),
              const SizedBox(height: 8),
              FilterChip(
                label: const Text('Solo alumnos sin pulsera'),
                selected: _onlyWithout,
                onSelected: (v) => setState(() => _onlyWithout = v),
              ),
              const SizedBox(height: 8),
              if (_students == null)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (visible.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    _onlyWithout && _query.isEmpty
                        ? '¡Todos los alumnos de este curso tienen pulsera!'
                        : 'No hay alumnos para mostrar.',
                    textAlign: TextAlign.center,
                    style: theme.uiText(color: theme.textSec),
                  ),
                )
              else
                for (final s in visible)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: theme.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: theme.border),
                      ),
                      child: ListTile(
                        minVerticalPadding: 12,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        leading: Icon(
                          s.hasCard ? Icons.check_circle_rounded : Icons.watch_outlined,
                          color: s.hasCard ? AamColors.success : theme.textSec,
                        ),
                        title: Text('${s.lastName}, ${s.firstName}', style: theme.uiText(size: 15, weight: FontWeight.w600)),
                        subtitle: Text(
                          s.hasCard ? 'Pulsera ${s.nfcUid}' : 'Sin pulsera',
                          style: theme.uiText(size: 12.5, color: theme.textSec),
                        ),
                        trailing: Text(
                          s.hasCard ? 'Cambiar' : 'Vincular',
                          style: theme.uiText(size: 13, weight: FontWeight.w700, color: AamColors.cyan),
                        ),
                        onTap: () => _link(s),
                      ),
                    ),
                  ),
            ],
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Avisos a Dirección
// ---------------------------------------------------------------------------

class _NoticesCard extends StatefulWidget {
  const _NoticesCard({required this.prec});
  final PreceptorController prec;

  @override
  State<_NoticesCard> createState() => _NoticesCardState();
}

class _NoticesCardState extends State<_NoticesCard> {
  final _message = TextEditingController();
  List<Notice>? _sent;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await widget.prec.api.precMyNotices();
      if (mounted) setState(() => _sent = list);
    } catch (_) {
      if (mounted) setState(() => _sent = const []);
    }
  }

  Future<void> _send() async {
    final msg = _message.text.trim();
    if (msg.isEmpty) {
      showAamSnack(context, 'Escribí el mensaje del aviso.', isError: true);
      return;
    }
    setState(() => _sending = true);
    try {
      await widget.prec.api.precSendNotice(msg);
      _message.clear();
      if (mounted) showAamSnack(context, 'Aviso enviado a Dirección.');
      await _load();
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final sent = _sent;
    return AamCard(
      accent: AamColors.gold,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionTitle(
            icon: Icons.campaign_outlined,
            color: AamColors.gold,
            title: 'Avisos a Dirección',
            subtitle: 'Dirección lo recibe como notificación en su panel.',
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _message,
            minLines: 3,
            maxLines: 6,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Mensaje', hintText: 'ej. Mañana el 4to 1ra sale antes por un acto.'),
          ),
          const SizedBox(height: 6),
          BigButton(
            label: 'Enviar a Dirección',
            icon: Icons.send_rounded,
            color: AamColors.primary,
            loading: _sending,
            onPressed: _send,
          ),
          const SizedBox(height: 18),
          Text('Avisos enviados', style: theme.uiText(size: 14, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (sent == null)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (sent.isEmpty)
            Text('Todavía no enviaste avisos.', style: theme.uiText(size: 13, color: theme.textSec))
          else
            for (final n in sent.take(10))
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: theme.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(n.message, style: theme.uiText(size: 13.5, height: 1.4)),
                    const SizedBox(height: 6),
                    // Fecha y estado; en pantallas angostas el estado baja a otra línea.
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${shortDate(ymd(n.createdAt.toLocal()))} · ${hhmm(n.createdAt)}',
                          style: theme.uiText(size: 12, color: theme.textSec),
                        ),
                        _noticePill(n),
                      ],
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

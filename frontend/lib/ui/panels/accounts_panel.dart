import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/aam_models.dart';
import '../../state/aam_controller.dart';
import '../shared/account_avatar.dart';

/// Sección "Cuentas": cuentas de dirección y de preceptores (solo para dirección).
class AccountsPanel extends StatelessWidget {
  const AccountsPanel({super.key, required this.controller});

  final AamController controller;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final direccion = controller.accounts.where((a) => a.isAdmin).toList();
    final preceptores = controller.accounts.where((a) => !a.isAdmin).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(40, 8, 40, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AamSectionHeader(
            title: 'Cuentas',
            subtitle: 'Creá y administrá las cuentas de dirección y de preceptores. A cada preceptor le asignás sus cursos.',
          ),
          const SizedBox(height: 22),
          if (!controller.isAdmin)
            AamCard(
              child: Text('Solo las cuentas de dirección pueden administrar cuentas.', style: theme.uiText(color: theme.textSec)),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final left = _AccountsCard(
                  controller: controller,
                  title: 'Dirección',
                  subtitle: 'Acceso completo al panel de Dirección.',
                  role: 'admin',
                  accounts: direccion,
                  accent: AamColors.sky,
                );
                final right = _AccountsCard(
                  controller: controller,
                  title: 'Preceptores',
                  subtitle: 'Cada uno ve solo sus cursos asignados.',
                  role: 'operator',
                  accounts: preceptores,
                  accent: AamColors.teal,
                );
                // Lado a lado mientras haya espacio; en pantallas chicas, una debajo de la otra.
                if (constraints.maxWidth < 900) {
                  return Column(children: [left, const SizedBox(height: 22), right]);
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: left),
                    const SizedBox(width: 22),
                    Expanded(child: right),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _AccountsCard extends StatefulWidget {
  const _AccountsCard({
    required this.controller,
    required this.title,
    required this.subtitle,
    required this.role,
    required this.accounts,
    required this.accent,
  });

  final AamController controller;
  final String title;
  final String subtitle;
  final String role;
  final List<Account> accounts;
  final Color accent;

  @override
  State<_AccountsCard> createState() => _AccountsCardState();
}

class _AccountsCardState extends State<_AccountsCard> {
  String _query = '';

  AamController get controller => widget.controller;
  String get role => widget.role;
  bool get _isPreceptor => role == 'operator';

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final title = widget.title;
    final subtitle = widget.subtitle;
    final courseNames = {for (final c in controller.courses) c.id: c.name};
    // Lupa de esta tabla: busca por nombre, usuario o (preceptores) cursos asignados.
    final accounts = [
      for (final a in widget.accounts)
        if (aamMatches(_query, [a.fullName, a.username, for (final id in a.courseIds) courseNames[id] ?? ''])) a,
    ];
    return AamCard(
      accent: widget.accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.displayText(size: 24), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.uiText(size: 13, color: theme.textSec),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AamPrimaryButton(
                label: 'Nueva cuenta',
                icon: Icons.person_add_alt_1_rounded,
                onPressed: () => _openAccountForm(context),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              isDense: true,
              hintText: _isPreceptor ? 'Buscar preceptor, usuario o curso…' : 'Buscar por nombre o usuario…',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
            ),
          ),
          const SizedBox(height: 10),
          if (accounts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                widget.accounts.isEmpty ? 'No hay cuentas cargadas.' : 'Ninguna cuenta coincide con "$_query".',
                style: theme.uiText(color: theme.textSec),
              ),
            )
          else
            AamFullWidthTable(
              table: DataTable(
                columnSpacing: 16,
                horizontalMargin: 10,
                dataRowMinHeight: 56,
                dataRowMaxHeight: 72,
                columns: [
                  const DataColumn(label: Text('Cuenta')),
                  const DataColumn(label: Text('Estado')),
                  if (_isPreceptor) const DataColumn(label: Text('Cursos')),
                  const DataColumn(label: Text('Acciones')),
                ],
                rows: [for (final a in accounts) _row(context, a, courseNames)],
              ),
            ),
        ],
      ),
    );
  }

  DataRow _row(BuildContext context, Account a, Map<String, String> courseNames) {
    final theme = AamThemeController.instance;
    final actions = _AccountActions(controller: controller, account: a);
    final assigned = [for (final id in a.courseIds) courseNames[id] ?? '—'];
    return DataRow(
      cells: [
        // Nombre y, debajo, el usuario con el que inicia sesión.
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AccountAvatar(controller: controller, accountId: a.id, name: a.fullName, size: 38),
              const SizedBox(width: 12),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(a.fullName, style: theme.uiText(weight: FontWeight.w700)),
                      if (actions.isSelf) ...[const SizedBox(width: 8), const AamPill(label: 'Vos', color: AamColors.info)],
                    ],
                  ),
                  Text(a.username, style: theme.monoText(size: 11.5, color: theme.textSec)),
                ],
              ),
            ],
          ),
        ),
        DataCell(AamPill(label: a.isActive ? 'Activa' : 'Deshabilitada', color: a.isActive ? AamColors.success : theme.textSec)),
        if (_isPreceptor)
          DataCell(
            assigned.isEmpty
                ? Text('Sin cursos', style: theme.uiText(size: 12.5, color: theme.tint(AamColors.warning)))
                : Tooltip(
                    message: assigned.join(', '),
                    child: Text(assigned.join(', '), overflow: TextOverflow.ellipsis, style: theme.uiText(size: 13)),
                  ),
          ),
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_isPreceptor)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Asignar cursos',
                  onPressed: () => actions.openCourseAssignment(context),
                  icon: Icon(Icons.class_outlined, size: 19, color: theme.tint(AamColors.teal)),
                ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Editar cuenta',
                onPressed: () => _openAccountForm(context, a),
                icon: const Icon(Icons.edit_outlined, size: 19),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: a.isActive ? 'Deshabilitar cuenta' : 'Habilitar cuenta',
                onPressed: actions.isSelf ? null : () => actions.toggleActive(context),
                icon: Icon(
                  a.isActive ? Icons.block_rounded : Icons.check_circle_outline_rounded,
                  size: 19,
                  color: actions.isSelf ? null : theme.tint(a.isActive ? AamColors.warning : AamColors.success),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Eliminar cuenta',
                onPressed: actions.isSelf ? null : () => actions.delete(context),
                icon: Icon(Icons.delete_outline_rounded, size: 19, color: actions.isSelf ? null : theme.tint(AamColors.danger)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openAccountForm(BuildContext context, [Account? existing]) async {
    final theme = AamThemeController.instance;
    bool obscure = true;
    final editing = existing != null;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AamTextControllers(
        initialTexts: [existing?.fullName ?? '', existing?.username ?? '', ''],
        builder: (ctx, c) {
          final nameCtrl = c[0];
          final userCtrl = c[1];
          final passCtrl = c[2];
          return StatefulBuilder(
            builder: (ctx, setModalState) => AlertDialog(
              title: Text(editing ? 'Editar cuenta' : (_isPreceptor ? 'Nuevo preceptor' : 'Nueva cuenta de dirección')),
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'Nombre y apellido'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: userCtrl,
                      decoration: const InputDecoration(labelText: 'Usuario (para iniciar sesión)', hintText: 'ej. lgomez'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: passCtrl,
                      obscureText: obscure,
                      decoration: InputDecoration(
                        labelText: editing ? 'Nueva contraseña (dejar vacío para no cambiarla)' : 'Contraseña',
                        suffixIcon: IconButton(
                          onPressed: () => setModalState(() => obscure = !obscure),
                          icon: Icon(obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('Mínimo 8 caracteres.', style: theme.uiText(size: 12, color: theme.textSec)),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
                ElevatedButton(
                  onPressed: () async {
                    try {
                      if (editing) {
                        await controller.updateAccount(
                          existing,
                          username: userCtrl.text.trim(),
                          fullName: nameCtrl.text.trim(),
                          password: passCtrl.text,
                        );
                      } else {
                        await controller.createAccount(
                          username: userCtrl.text.trim(),
                          fullName: nameCtrl.text.trim(),
                          password: passCtrl.text,
                          role: role,
                        );
                      }
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                        showAamSnack(context, editing ? 'Cuenta actualizada.' : 'Cuenta creada.');
                      }
                    } catch (e) {
                      if (ctx.mounted) showAamSnack(ctx, e.toString(), isError: true);
                    }
                  },
                  child: Text(editing ? 'Guardar' : 'Crear cuenta'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Acciones sobre una cuenta (habilitar, eliminar, asignar cursos), usadas por la tabla.
class _AccountActions {
  const _AccountActions({required this.controller, required this.account});

  final AamController controller;
  final Account account;

  bool get isSelf => controller.currentUser?.id == account.id;

  Future<void> toggleActive(BuildContext context) async {
    try {
      await controller.updateAccount(account, isActive: !account.isActive);
      if (context.mounted) {
        showAamSnack(context, account.isActive ? 'Cuenta deshabilitada: ya no puede iniciar sesión.' : 'Cuenta habilitada.');
      }
    } catch (e) {
      if (context.mounted) showAamSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> delete(BuildContext context) async {
    final ok = await showAamConfirm(
      context,
      title: 'Eliminar cuenta',
      message:
          '¿Eliminar la cuenta de ${account.fullName}? Esta acción no se puede deshacer. '
          'Si la cuenta ya registró actividad, conviene deshabilitarla en lugar de eliminarla.',
      confirmLabel: 'Eliminar',
      danger: true,
    );
    if (!ok) return;
    try {
      await controller.deleteAccount(account.id);
      if (context.mounted) showAamSnack(context, 'Cuenta eliminada.');
    } catch (e) {
      if (context.mounted) showAamSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> openCourseAssignment(BuildContext context) async {
    final theme = AamThemeController.instance;
    final selected = {...account.courseIds};
    // Cursos que ya tiene otro preceptor (un curso tiene un solo preceptor).
    final takenBy = <String, String>{
      for (final other in controller.accounts)
        if (!other.isAdmin && other.id != account.id)
          for (final c in other.courseIds) c: other.fullName,
    };

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Cursos de ${account.fullName}'),
          content: SizedBox(
            width: 420,
            child: controller.courses.isEmpty
                ? Text('Todavía no hay cursos. Crealos en "Alumnos y cursos".', style: theme.uiText(color: theme.textSec))
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Marcá los cursos que va a atender este preceptor.',
                        style: theme.uiText(size: 13, color: theme.textSec),
                      ),
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 360),
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (final c in controller.courses)
                              CheckboxListTile(
                                value: selected.contains(c.id),
                                onChanged: takenBy.containsKey(c.id)
                                    ? null
                                    : (v) => setModalState(() => v == true ? selected.add(c.id) : selected.remove(c.id)),
                                title: Text(c.name, style: theme.uiText(size: 14)),
                                subtitle: takenBy.containsKey(c.id)
                                    ? Text('Asignado a ${takenBy[c.id]}', style: theme.uiText(size: 12, color: theme.textSec))
                                    : null,
                                controlAffinity: ListTileControlAffinity.leading,
                                dense: true,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await controller.setPreceptorCourses(account.id, selected.toList());
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    showAamSnack(context, 'Cursos asignados a ${account.fullName}.');
                  }
                } catch (e) {
                  if (ctx.mounted) showAamSnack(ctx, e.toString(), isError: true);
                }
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }
}

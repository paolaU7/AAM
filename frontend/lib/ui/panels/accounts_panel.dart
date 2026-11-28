import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/aam_models.dart';
import '../../state/aam_controller.dart';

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
          else ...[
            _AccountsCard(
              controller: controller,
              title: 'Cuentas de dirección',
              subtitle: 'Personal de dirección: acceso completo al panel de administración.',
              role: 'admin',
              accounts: direccion,
              accent: AamColors.sky,
            ),
            const SizedBox(height: 22),
            _AccountsCard(
              controller: controller,
              title: 'Cuentas de preceptores',
              subtitle: 'Cada preceptor verá únicamente los cursos que tenga asignados para cargar la asistencia diaria.',
              role: 'operator',
              accounts: preceptores,
              accent: AamColors.teal,
            ),
          ],
        ],
      ),
    );
  }
}

class _AccountsCard extends StatelessWidget {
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

  bool get _isPreceptor => role == 'operator';

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return AamCard(
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AamCardHeader(
            title: title,
            subtitle: subtitle,
            actions: [
              AamPrimaryButton(
                label: _isPreceptor ? 'Nuevo preceptor' : 'Nueva cuenta de dirección',
                icon: Icons.person_add_alt_1_rounded,
                onPressed: () => _openAccountForm(context),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (accounts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text('No hay cuentas cargadas.', style: theme.uiText(color: theme.textSec)),
            ),
          for (final a in accounts) _AccountRow(controller: controller, account: a, onEdit: () => _openAccountForm(context, a)),
        ],
      ),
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

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.controller, required this.account, required this.onEdit});

  final AamController controller;
  final Account account;
  final VoidCallback onEdit;

  bool get _isSelf => controller.currentUser?.id == account.id;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final courseNames = {for (final c in controller.courses) c.id: c.name};
    final assigned = [for (final id in account.courseIds) courseNames[id] ?? '—'];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.border),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(account.fullName, style: theme.uiText(size: 15, weight: FontWeight.w700)),
                    AamPill(
                      label: account.isActive ? 'Activa' : 'Deshabilitada',
                      color: account.isActive ? AamColors.success : theme.textSec,
                    ),
                    if (_isSelf) const AamPill(label: 'Tu cuenta', color: AamColors.info),
                  ],
                ),
                const SizedBox(height: 4),
                Text('Usuario: ${account.username}', style: theme.monoText(size: 12, color: theme.textSec)),
                if (!account.isAdmin) ...[
                  const SizedBox(height: 8),
                  if (assigned.isEmpty)
                    Text('Sin cursos asignados', style: theme.uiText(size: 12.5, color: AamColors.warning))
                  else
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [for (final n in assigned) AamPill(label: n, color: AamColors.violet)],
                    ),
                ],
              ],
            ),
          ),
          Wrap(
            spacing: 4,
            children: [
              if (!account.isAdmin)
                AamSecondaryButton(
                  label: 'Asignar cursos',
                  icon: Icons.class_outlined,
                  color: AamColors.teal,
                  onPressed: () => _openCourseAssignment(context),
                ),
              IconButton(tooltip: 'Editar cuenta', onPressed: onEdit, icon: const Icon(Icons.edit_outlined, size: 19)),
              IconButton(
                tooltip: account.isActive ? 'Deshabilitar cuenta' : 'Habilitar cuenta',
                onPressed: _isSelf ? null : () => _toggleActive(context),
                icon: Icon(
                  account.isActive ? Icons.block_rounded : Icons.check_circle_outline_rounded,
                  size: 19,
                  color: _isSelf ? null : (account.isActive ? AamColors.warning : AamColors.success),
                ),
              ),
              IconButton(
                tooltip: 'Eliminar cuenta',
                onPressed: _isSelf ? null : () => _delete(context),
                icon: Icon(Icons.delete_outline_rounded, size: 19, color: _isSelf ? null : AamColors.danger),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _toggleActive(BuildContext context) async {
    try {
      await controller.updateAccount(account, isActive: !account.isActive);
      if (context.mounted) {
        showAamSnack(context, account.isActive ? 'Cuenta deshabilitada: ya no puede iniciar sesión.' : 'Cuenta habilitada.');
      }
    } catch (e) {
      if (context.mounted) showAamSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> _delete(BuildContext context) async {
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

  Future<void> _openCourseAssignment(BuildContext context) async {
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

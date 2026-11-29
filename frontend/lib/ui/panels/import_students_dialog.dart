import 'package:flutter/material.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/aam_models.dart';
import '../../data/services/device_tools.dart';
import '../../data/services/download_helper.dart';
import '../../state/aam_controller.dart';

/// Flujo completo de importación: explicación → elegir archivo → vista previa → importar.
/// [file] permite saltear el selector (lo usan los tests).
Future<void> showImportStudentsDialog(BuildContext context, AamController controller, {PickedFile? file}) async {
  final picked = file ?? await showDialog<PickedFile>(context: context, builder: (ctx) => _IntroDialog(controller: controller));
  if (picked == null || !context.mounted) return;

  ImportResult preview;
  try {
    preview = await controller.api.importStudents(picked.name, picked.bytes, confirm: false);
  } catch (e) {
    if (context.mounted) showAamSnack(context, e.toString(), isError: true);
    return;
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => _PreviewDialog(controller: controller, file: picked, preview: preview),
  );
}

class _IntroDialog extends StatefulWidget {
  const _IntroDialog({required this.controller});
  final AamController controller;

  @override
  State<_IntroDialog> createState() => _IntroDialogState();
}

class _IntroDialogState extends State<_IntroDialog> {
  bool _picking = false;
  bool _downloading = false;

  Future<void> _downloadTemplate() async {
    setState(() => _downloading = true);
    try {
      const name = 'AAM - Plantilla curso con alumnos.xlsx';
      triggerFileDownload(name, await widget.controller.api.downloadImportTemplate());
      if (mounted) showAamSnack(context, 'Plantilla descargada: $name');
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _pick() async {
    setState(() => _picking = true);
    final f = await pickFile(accept: '.xlsx,.csv,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet,text/csv');
    if (!mounted) return;
    setState(() => _picking = false);
    if (f == null) return;
    if (f.bytes.length > 5 * 1024 * 1024) {
      showAamSnack(context, 'El archivo supera los 5 MB.', isError: true);
      return;
    }
    Navigator.pop(context, f);
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    Widget step(String n, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: AamColors.primary.withValues(alpha: 0.25),
            child: Text(n, style: theme.uiText(size: 11.5, weight: FontWeight.w700)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: theme.uiText(size: 13.5, height: 1.45))),
        ],
      ),
    );
    return AlertDialog(
      title: const Text('Importar alumnos'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cada planilla carga los alumnos de un curso.', style: theme.uiText(size: 14, color: theme.textSec)),
            const SizedBox(height: 14),
            step('1', 'Completá el año y la división del curso (solo el número, del 1 al 7).'),
            step(
              '2',
              'Cargá una fila por alumno: DNI (sin puntos ni espacios), nombre/s, apellido/s y, si corresponde, la letra del grupo de taller.',
            ),
            step('3', 'Subí el archivo en formato Excel (.xlsx) o CSV. Antes de guardar vas a ver una vista previa.'),
            const SizedBox(height: 6),
            Text(
              'Si el curso o los talleres no existen se crean solos. Si un alumno ya está en ese curso, se actualizan sus datos.',
              style: theme.uiText(size: 12.5, color: theme.textSec, height: 1.4),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: _downloading ? null : _downloadTemplate,
          icon: const Icon(Icons.download_rounded, size: 18),
          label: const Text('Descargar plantilla'),
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        ElevatedButton.icon(
          onPressed: _picking ? null : _pick,
          icon: const Icon(Icons.upload_file_rounded, size: 18),
          label: const Text('Elegir archivo'),
        ),
      ],
    );
  }
}

class _PreviewDialog extends StatefulWidget {
  const _PreviewDialog({required this.controller, required this.file, required this.preview});

  final AamController controller;
  final PickedFile file;
  final ImportResult preview;

  @override
  State<_PreviewDialog> createState() => _PreviewDialogState();
}

class _PreviewDialogState extends State<_PreviewDialog> {
  bool _importing = false;

  Future<void> _import() async {
    setState(() => _importing = true);
    try {
      final res = await widget.controller.api.importStudents(widget.file.name, widget.file.bytes, confirm: true);
      await widget.controller.refreshAll();
      if (!mounted) return;
      Navigator.pop(context);
      final parts = [
        if (res.created > 0) '${res.created} alumno(s) creado(s)',
        if (res.updated > 0) '${res.updated} actualizado(s)',
      ];
      final failed = res.applyFailures.length;
      showAamSnack(
        context,
        'Importación de ${res.courseName}: ${parts.join(' y ')}.${failed > 0 ? ' $failed fila(s) no se pudieron importar.' : ''}',
        isError: failed > 0,
      );
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final p = widget.preview;
    final valid = p.toCreate + p.toUpdate;

    Widget stat(String label, int value, Color color) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Column(
          children: [
            Text('$value', style: theme.displayText(size: 26, color: theme.tint(color))),
            Text(label, style: theme.uiText(size: 12, color: theme.textSec)),
          ],
        ),
      ),
    );

    return AlertDialog(
      title: Text('Vista previa: ${p.courseName}'),
      content: SizedBox(
        width: 640,
        height: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                AamPill(
                  label: p.courseExists ? 'Curso existente' : 'Se va a crear el curso ${p.courseName}',
                  color: p.courseExists ? AamColors.info : AamColors.violet,
                  icon: Icons.class_outlined,
                ),
                if (p.groupsToCreate.isNotEmpty)
                  AamPill(
                    label: 'Se crean talleres: ${p.groupsToCreate.join(', ')}',
                    color: AamColors.gold,
                    icon: Icons.handyman_outlined,
                  ),
                AamPill(label: widget.file.name, color: theme.textSec, icon: Icons.description_outlined),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                stat('Nuevos', p.toCreate, AamColors.success),
                const SizedBox(width: 8),
                stat('Se actualizan', p.toUpdate, AamColors.info),
                const SizedBox(width: 8),
                stat('Con errores', p.withErrors, AamColors.danger),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.separated(
                itemCount: p.rows.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (_, i) {
                  final r = p.rows[i];
                  final (color, icon, label) = switch (r.action) {
                    'create' => (AamColors.success, Icons.add_circle_outline_rounded, 'Nuevo'),
                    'update' => (AamColors.info, Icons.sync_rounded, 'Actualiza'),
                    _ => (AamColors.danger, Icons.error_outline_rounded, 'Error'),
                  };
                  final name = '${r.lastName}, ${r.firstName}'.replaceAll(RegExp(r'^, |, $'), '');
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: theme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: color.withValues(alpha: r.action == 'error' ? 0.5 : 0.25)),
                    ),
                    child: Row(
                      children: [
                        Icon(icon, size: 20, color: theme.tint(color)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name.isEmpty ? '(sin nombre)' : name,
                                style: theme.uiText(size: 13.5, weight: FontWeight.w600),
                              ),
                              Text(
                                [
                                  'Fila ${r.line}',
                                  if (r.dni.isNotEmpty) 'DNI ${r.dni}',
                                  if (r.group.isNotEmpty) 'Taller ${r.group}',
                                ].join(' · '),
                                style: theme.uiText(size: 12, color: theme.textSec),
                              ),
                              if (r.error.isNotEmpty)
                                Text(r.error, style: theme.uiText(size: 12, color: theme.tint(AamColors.danger))),
                            ],
                          ),
                        ),
                        AamPill(label: label, color: color),
                      ],
                    ),
                  );
                },
              ),
            ),
            if (p.withErrors > 0) ...[
              const SizedBox(height: 8),
              Text(
                'Las filas con errores no se importan. Podés corregirlas en la planilla y volver a importarla: los alumnos ya cargados se actualizan, no se duplican.',
                style: theme.uiText(size: 12, color: theme.textSec, height: 1.4),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _importing ? null : () => Navigator.pop(context), child: const Text('Cancelar')),
        ElevatedButton.icon(
          onPressed: valid == 0 || _importing ? null : _import,
          icon: _importing
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.check_rounded, size: 18),
          label: Text(valid == 0 ? 'No hay alumnos válidos' : 'Importar $valid alumno(s)'),
        ),
      ],
    );
  }
}

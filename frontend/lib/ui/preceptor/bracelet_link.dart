import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/services/aam_api_client.dart';
import '../../data/services/device_tools.dart';
import 'prec_common.dart';

/// Vincula una pulsera o tarjeta (SUBE/NFC) a un alumno: se lee apoyándola en el
/// celular (Web NFC) o se escribe el código. Si la pulsera es de otro alumno, pide
/// confirmación para pasarla. Devuelve true si quedó vinculada.
Future<bool> linkBraceletFlow(
  BuildContext context,
  AamApiClient api, {
  required String studentId,
  required String studentName,
}) async {
  final uid = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: AamThemeController.instance.dialogBg,
    showDragHandle: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => _LinkSheet(studentName: studentName),
  );
  if (uid == null || uid.isEmpty || !context.mounted) return false;
  return _assign(context, api, studentId, studentName, uid);
}

Future<bool> _assign(
  BuildContext context,
  AamApiClient api,
  String studentId,
  String name,
  String uid, {
  bool force = false,
}) async {
  try {
    await api.precAssignBracelet(studentId, uid, force: force);
    if (context.mounted) showAamSnack(context, 'Pulsera vinculada a $name.');
    return true;
  } on AamApiException catch (e) {
    if (!context.mounted) return false;
    if (e.statusCode == 409 && !force) {
      final ok = await showAamConfirm(
        context,
        title: 'Pulsera en uso',
        message: '${e.message}\n\n¿Querés pasarla a $name?',
        confirmLabel: 'Reasignar',
      );
      if (ok && context.mounted) return _assign(context, api, studentId, name, uid, force: true);
      return false;
    }
    showAamSnack(context, e.message, isError: true);
    return false;
  } catch (e) {
    if (context.mounted) showAamSnack(context, e.toString(), isError: true);
    return false;
  }
}

class _LinkSheet extends StatefulWidget {
  const _LinkSheet({required this.studentName});
  final String studentName;

  @override
  State<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<_LinkSheet> {
  final _code = TextEditingController();
  bool _scanning = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    setState(() {
      _scanning = true;
      _error = null;
    });
    try {
      final serial = await scanNfcSerial();
      if (mounted) Navigator.pop(context, serial);
    } catch (e) {
      if (mounted) {
        setState(() {
          _scanning = false;
          _error = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Vincular pulsera', style: theme.displayText(size: 26)),
          const SizedBox(height: 4),
          Text('Alumno: ${widget.studentName}', style: theme.uiText(size: 14, color: theme.textSec)),
          const SizedBox(height: 18),
          if (webNfcSupported) ...[
            if (_scanning)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AamColors.cyan.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AamColors.cyan.withValues(alpha: 0.5)),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Acercá la pulsera o tarjeta a la parte trasera del celular…',
                        style: theme.uiText(size: 14, weight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              )
            else
              BigButton(label: 'Acercar al celular', icon: Icons.nfc_rounded, onPressed: _scan),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: Divider(color: theme.border)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text('o ingresá el código', style: theme.uiText(size: 12, color: theme.textSec)),
                ),
                Expanded(child: Divider(color: theme.border)),
              ],
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F: -]'))],
            decoration: const InputDecoration(labelText: 'Código de la pulsera (UID)', hintText: 'ej. 04A1B2C3D4E5F6'),
            onSubmitted: (v) => Navigator.pop(context, v.trim()),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(context, _code.text.trim()),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            icon: const Icon(Icons.check_rounded),
            label: const Text('Vincular con el código'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: theme.uiText(size: 13, color: AamColors.danger)),
          ],
          if (!webNfcSupported) ...[
            const SizedBox(height: 10),
            Text(
              'Para leer la pulsera apoyándola en el celular, abrí el panel con Chrome en un Android con NFC.',
              style: theme.uiText(size: 12, color: theme.textSec, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

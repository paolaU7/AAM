import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/aam_theme.dart';
import '../../core/widgets/aam_widgets.dart';
import '../../data/models/preceptor_models.dart';
import '../../data/services/aam_api_client.dart';
import '../../data/services/device_tools.dart';
import 'prec_common.dart';

/// Ficha del alumno, organizada en pestañas para que no sea larga en el celular.
class StudentProfilePage extends StatefulWidget {
  const StudentProfilePage({super.key, required this.api, required this.studentId});

  final AamApiClient api;
  final String studentId;

  @override
  State<StudentProfilePage> createState() => _StudentProfilePageState();
}

class _StudentProfilePageState extends State<StudentProfilePage> {
  StudentProfile? _profile;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await widget.api.precStudentProfile(widget.studentId);
      if (mounted) {
        setState(() {
          _profile = p;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final p = _profile;
    return AamBackdrop(
      child: DefaultTabController(
        length: 4,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            title: Text(p == null ? 'Ficha del alumno' : p.student.firstName, style: theme.displayText(size: 24)),
            bottom: p == null
                ? null
                : TabBar(
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    labelStyle: theme.uiText(size: 14, weight: FontWeight.w700),
                    unselectedLabelStyle: theme.uiText(size: 14),
                    indicatorColor: AamColors.primaryLight,
                    tabs: const [
                      Tab(text: 'Datos'),
                      Tab(text: 'Asistencia'),
                      Tab(text: 'Certificados'),
                      Tab(text: 'Retiros'),
                    ],
                  ),
          ),
          body: p == null
              ? (_error != null
                    ? PrecEmpty(
                        icon: Icons.error_outline_rounded,
                        title: 'No se pudo abrir la ficha',
                        message: _error,
                        action: OutlinedButton(onPressed: _load, child: const Text('Reintentar')),
                      )
                    : const Center(child: CircularProgressIndicator()))
              : TabBarView(
                  children: [
                    _DataTab(api: widget.api, profile: p, onChanged: _load),
                    _HistoryTab(api: widget.api, studentId: p.student.id),
                    _CertificatesTab(api: widget.api, studentId: p.student.id, onChanged: _load),
                    _DeparturesTab(api: widget.api, studentId: p.student.id, onChanged: _load),
                  ],
                ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Datos + pulsera + resumen
// ---------------------------------------------------------------------------

class _DataTab extends StatelessWidget {
  const _DataTab({required this.api, required this.profile, required this.onChanged});

  final AamApiClient api;
  final StudentProfile profile;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final s = profile.student;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        PrecWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AamCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${s.firstName} ${s.lastName}', style: theme.displayText(size: 28)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        AamPill(label: s.courseName, color: AamColors.violet, icon: Icons.class_outlined),
                        if (s.hasWorkshopGroup)
                          AamPill(label: s.workshopGroupName, color: AamColors.gold, icon: Icons.handyman_outlined),
                        if (profile.isRepeating) const AamPill(label: 'Recursante', color: AamColors.info),
                        if (!s.isActive) const AamPill(label: 'Inactivo', color: AamColors.danger),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _InfoLine(label: 'DNI', value: s.dni.isEmpty ? '—' : s.dni),
                    _InfoLine(
                      label: 'Fecha de nacimiento',
                      value: profile.birthDate == null ? '—' : shortDate(profile.birthDate!),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text('Últimos 30 días', style: theme.uiText(size: 14, weight: FontWeight.w700)),
              const SizedBox(height: 8),
              StatRow(
                children: [
                  StatTile(label: 'Presente', value: profile.present, color: AamColors.success),
                  StatTile(label: 'Tarde', value: profile.late, color: AamColors.warning),
                  StatTile(label: 'Ausente', value: profile.absent, color: AamColors.danger),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Cuenta los días con registro. ${profile.certificates} certificado(s) · ${profile.earlyDepartures} retiro(s) anticipado(s).',
                style: theme.uiText(size: 12, color: theme.textSec),
              ),
              const SizedBox(height: 18),
              _BraceletCard(api: api, profile: profile, onChanged: onChanged),
            ],
          ),
        ),
      ],
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: theme.uiText(size: 13.5, color: theme.textSec)),
          ),
          Text(value, style: theme.uiText(size: 14, weight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _BraceletCard extends StatefulWidget {
  const _BraceletCard({required this.api, required this.profile, required this.onChanged});

  final AamApiClient api;
  final StudentProfile profile;
  final Future<void> Function() onChanged;

  @override
  State<_BraceletCard> createState() => _BraceletCardState();
}

class _BraceletCardState extends State<_BraceletCard> {
  bool _busy = false;

  Future<void> _assign(String uid, {bool force = false}) async {
    setState(() => _busy = true);
    try {
      await widget.api.precAssignBracelet(widget.profile.student.id, uid, force: force);
      await widget.onChanged();
      if (mounted) showAamSnack(context, 'Pulsera vinculada.');
    } on AamApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 409 && !force) {
        // La pulsera es de otro alumno: confirmar reasignación.
        final ok = await showAamConfirm(
          context,
          title: 'Pulsera en uso',
          message: '${e.message}\n\n¿Querés pasarla a ${widget.profile.student.firstName}?',
          confirmLabel: 'Reasignar',
        );
        if (ok) {
          setState(() => _busy = false);
          return _assign(uid, force: true);
        }
      } else {
        showAamSnack(context, e.message, isError: true);
      }
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scanWithPhone() async {
    setState(() => _busy = true);
    showAamSnack(context, 'Acercá la pulsera a la parte trasera del celular…');
    try {
      final serial = await scanNfcSerial();
      if (mounted) setState(() => _busy = false);
      await _assign(serial);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showAamSnack(context, e.toString().replaceFirst('Bad state: ', ''), isError: true);
      }
    }
  }

  Future<void> _enterCode() async {
    final uid = await showDialog<String>(
      context: context,
      builder: (ctx) => AamTextControllers(
        initialTexts: const [''],
        builder: (ctx, c) => AlertDialog(
          title: const Text('Código de la pulsera'),
          content: SizedBox(
            width: 380,
            child: TextField(
              controller: c[0],
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F: -]'))],
              decoration: const InputDecoration(labelText: 'Código (UID)', hintText: 'ej. 04A1B2C3D4E5F6'),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, c[0].text.trim()), child: const Text('Vincular')),
          ],
        ),
      ),
    );
    if (uid != null && uid.isNotEmpty) await _assign(uid);
  }

  Future<void> _unlink() async {
    final ok = await showAamConfirm(
      context,
      title: 'Desvincular pulsera',
      message: 'La pulsera queda libre para asignarla a otro alumno. ¿Continuar?',
      confirmLabel: 'Desvincular',
      danger: true,
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await widget.api.precUnlinkBracelet(widget.profile.student.id);
      await widget.onChanged();
      if (mounted) showAamSnack(context, 'Pulsera desvinculada.');
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    final s = widget.profile.student;
    return AamCard(
      accent: s.hasCard ? AamColors.success : AamColors.cyan,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.watch_outlined, color: s.hasCard ? AamColors.success : theme.textSec),
              const SizedBox(width: 10),
              Text('Pulsera', style: theme.uiText(size: 16, weight: FontWeight.w700)),
              const Spacer(),
              if (s.hasCard)
                AamPill(label: s.nfcUid!, color: AamColors.success, mono: true)
              else
                AamPill(label: 'Sin pulsera', color: theme.textSec),
            ],
          ),
          const SizedBox(height: 14),
          if (webNfcSupported) ...[
            BigButton(
              label: s.hasCard ? 'Cambiar pulsera (acercarla al celular)' : 'Vincular pulsera (acercarla al celular)',
              icon: Icons.nfc_rounded,
              loading: _busy,
              onPressed: _scanWithPhone,
            ),
            const SizedBox(height: 10),
          ],
          OutlinedButton.icon(
            onPressed: _busy ? null : _enterCode,
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            icon: const Icon(Icons.keyboard_alt_outlined),
            label: Text(webNfcSupported ? 'Ingresar el código a mano' : 'Vincular ingresando el código'),
          ),
          if (s.hasCard) ...[
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: _busy ? null : _unlink,
              style: TextButton.styleFrom(foregroundColor: AamColors.danger, minimumSize: const Size.fromHeight(46)),
              icon: const Icon(Icons.link_off_rounded),
              label: const Text('Desvincular pulsera'),
            ),
          ],
          if (!webNfcSupported) ...[
            const SizedBox(height: 8),
            Text(
              'Para vincular apoyando la pulsera en el celular, abrí el panel con Chrome en un Android con NFC.',
              style: theme.uiText(size: 12, color: theme.textSec, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Historial de asistencia
// ---------------------------------------------------------------------------

class _HistoryTab extends StatefulWidget {
  const _HistoryTab({required this.api, required this.studentId});
  final AamApiClient api;
  final String studentId;

  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<_HistoryTab> with AutomaticKeepAliveClientMixin {
  List<AttendanceHistoryItem>? _items;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.api.precStudentHistory(widget.studentId);
      if (mounted) {
        setState(() {
          _items = items;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = AamThemeController.instance;
    final items = _items;
    if (items == null) {
      return _error != null
          ? PrecEmpty(icon: Icons.error_outline_rounded, title: 'No se pudo cargar el historial', message: _error)
          : const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          PrecWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Últimos 60 días', style: theme.uiText(size: 14, weight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('Los días sin registro no aparecen.', style: theme.uiText(size: 12, color: theme.textSec)),
                const SizedBox(height: 12),
                if (items.isEmpty)
                  const PrecEmpty(icon: Icons.event_busy_outlined, title: 'Sin registros en este período')
                else
                  for (final it in items)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: AamThemeController.instance.row,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AttStatus.of(it.status).color.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(capitalize(longDate(it.date)), style: theme.uiText(size: 14, weight: FontWeight.w600)),
                                const SizedBox(height: 2),
                                Text(_origin(it), style: theme.uiText(size: 12, color: theme.textSec)),
                                if (it.status != 'present' && it.status != 'late' && it.status != 'absent')
                                  Text(detailedStatusLabel(it.status), style: theme.uiText(size: 12, color: theme.textSec)),
                              ],
                            ),
                          ),
                          StatusChip(status: it.status),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _origin(AttendanceHistoryItem it) {
    final t = hhmm(it.entryTimestamp);
    final base = switch (it.source) {
      'nfc' => 'Tótem $t',
      'dni' => 'Tótem (DNI) $t',
      'qr' => 'QR $t',
      _ => 'Carga manual',
    };
    if (it.recordedByName.isEmpty) return base;
    return it.source == 'manual' ? 'Cargado por ${it.recordedByName}' : '$base · corregido por ${it.recordedByName}';
  }
}

// ---------------------------------------------------------------------------
// Certificados médicos
// ---------------------------------------------------------------------------

class _CertificatesTab extends StatefulWidget {
  const _CertificatesTab({required this.api, required this.studentId, required this.onChanged});
  final AamApiClient api;
  final String studentId;
  final Future<void> Function() onChanged;

  @override
  State<_CertificatesTab> createState() => _CertificatesTabState();
}

class _CertificatesTabState extends State<_CertificatesTab> with AutomaticKeepAliveClientMixin {
  List<MedicalCertificate>? _items;
  String? _error;
  String? _opening;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.api.precCertificates(widget.studentId);
      if (mounted) {
        setState(() {
          _items = items;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _open(MedicalCertificate c) async {
    setState(() => _opening = c.id);
    try {
      final (bytes, type) = await widget.api.precCertificateFile(c.id);
      openBytes(c.fileName.isEmpty ? 'certificado' : c.fileName, type, bytes);
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  Future<void> _create() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _NewCertificatePage(api: widget.api, studentId: widget.studentId),
      ),
    );
    if (created == true) {
      await _load();
      await widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = AamThemeController.instance;
    final items = _items;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null, // hay un botón por pestaña: sin animación compartida
        onPressed: _create,
        backgroundColor: AamColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Cargar certificado'),
      ),
      body: items == null
          ? (_error != null
                ? PrecEmpty(icon: Icons.error_outline_rounded, title: 'No se pudieron cargar los certificados', message: _error)
                : const Center(child: CircularProgressIndicator()))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                PrecWidth(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (items.isEmpty)
                        const PrecEmpty(
                          icon: Icons.medical_information_outlined,
                          title: 'Sin certificados cargados',
                          message: 'Cargá el certificado con una foto o un PDF.',
                        )
                      else
                        for (final c in items)
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AamThemeController.instance.row,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: theme.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.medical_information_outlined, color: AamColors.info),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        c.startDate == c.endDate
                                            ? shortDate(c.startDate)
                                            : '${shortDate(c.startDate)} al ${shortDate(c.endDate)}',
                                        style: theme.uiText(size: 15, weight: FontWeight.w700),
                                      ),
                                    ),
                                  ],
                                ),
                                if (c.notes.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(c.notes, style: theme.uiText(size: 13.5, height: 1.4)),
                                ],
                                const SizedBox(height: 6),
                                Text(
                                  c.uploadedBy.isEmpty ? 'Cargado' : 'Cargado por ${c.uploadedBy}',
                                  style: theme.uiText(size: 12, color: theme.textSec),
                                ),
                                if (c.hasFile) ...[
                                  const SizedBox(height: 10),
                                  OutlinedButton.icon(
                                    onPressed: _opening == c.id ? null : () => _open(c),
                                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                                    icon: _opening == c.id
                                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                        : const Icon(Icons.visibility_outlined),
                                    label: const Text('Ver archivo'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _NewCertificatePage extends StatefulWidget {
  const _NewCertificatePage({required this.api, required this.studentId});
  final AamApiClient api;
  final String studentId;

  @override
  State<_NewCertificatePage> createState() => _NewCertificatePageState();
}

class _NewCertificatePageState extends State<_NewCertificatePage> {
  DateTime _start = DateTime.now();
  DateTime _end = DateTime.now();
  final _notes = TextEditingController();
  PickedFile? _file;
  bool _saving = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool start) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: start ? _start : _end,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _start = picked;
        if (_end.isBefore(_start)) _end = _start;
      } else {
        _end = picked.isBefore(_start) ? _start : picked;
      }
    });
  }

  Future<void> _pickFile() async {
    final f = await pickFile();
    if (f == null) return;
    if (f.bytes.length > 5 * 1024 * 1024) {
      if (mounted) showAamSnack(context, 'El archivo supera los 5 MB. Probá con una foto más liviana.', isError: true);
      return;
    }
    setState(() => _file = f);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.api.precCreateCertificate(
        widget.studentId,
        startDate: ymd(_start),
        endDate: ymd(_end),
        notes: _notes.text.trim(),
        fileName: _file?.name,
        contentType: _file?.mimeType,
        fileBytes: _file?.bytes,
      );
      if (mounted) {
        showAamSnack(context, 'Certificado cargado.');
        Navigator.pop(context, true);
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
    return AamBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          title: Text('Nuevo certificado', style: theme.displayText(size: 24)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            PrecWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _DateField(label: 'Desde', value: _start, onTap: () => _pickDate(true)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _DateField(label: 'Hasta', value: _end, onTap: () => _pickDate(false)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _notes,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Observaciones (opcional)', hintText: 'ej. reposo por gripe'),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: _pickFile,
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                    icon: Icon(
                      _file == null ? Icons.photo_camera_outlined : Icons.check_circle_rounded,
                      color: _file == null ? null : AamColors.success,
                    ),
                    label: Text(_file == null ? 'Sacar foto o elegir archivo' : _file!.name, overflow: TextOverflow.ellipsis),
                  ),
                  const SizedBox(height: 6),
                  Text('Foto (JPG o PNG) o PDF, hasta 5 MB.', style: theme.uiText(size: 12, color: theme.textSec)),
                  const SizedBox(height: 24),
                  BigButton(label: 'Guardar certificado', icon: Icons.save_rounded, loading: _saving, onPressed: _save),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({required this.label, required this.value, required this.onTap});
  final String label;
  final DateTime value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = AamThemeController.instance;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today_rounded, size: 18)),
        child: Text(shortDate(ymd(value)), style: theme.uiText(size: 15, weight: FontWeight.w600)),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Retiros anticipados
// ---------------------------------------------------------------------------

class _DeparturesTab extends StatefulWidget {
  const _DeparturesTab({required this.api, required this.studentId, required this.onChanged});
  final AamApiClient api;
  final String studentId;
  final Future<void> Function() onChanged;

  @override
  State<_DeparturesTab> createState() => _DeparturesTabState();
}

class _DeparturesTabState extends State<_DeparturesTab> with AutomaticKeepAliveClientMixin {
  List<EarlyDeparture>? _items;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.api.precEarlyDepartures(widget.studentId);
      if (mounted) {
        setState(() {
          _items = items;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _create() async {
    final now = TimeOfDay.now();
    var time = now;
    final result = await showModalBottomSheet<(TimeOfDay, String)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AamThemeController.instance.dialogBg,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => AamTextControllers(
        initialTexts: const [''],
        builder: (ctx, c) => StatefulBuilder(
          builder: (ctx, setSheet) {
            final theme = AamThemeController.instance;
            String fmt(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
            return Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Registrar retiro', style: theme.displayText(size: 26)),
                  const SizedBox(height: 4),
                  Text('Se registra para hoy.', style: theme.uiText(size: 13, color: theme.textSec)),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final t = await showTimePicker(context: ctx, initialTime: time);
                      if (t != null) setSheet(() => time = t);
                    },
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                    icon: const Icon(Icons.access_time_rounded),
                    label: Text('Hora de salida: ${fmt(time)}', style: theme.uiText(size: 15, weight: FontWeight.w600)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: c[0],
                    minLines: 1,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Motivo', hintText: 'ej. lo retira la madre, turno médico'),
                  ),
                  const SizedBox(height: 18),
                  BigButton(
                    label: 'Guardar retiro',
                    icon: Icons.logout_rounded,
                    onPressed: () {
                      if (c[0].text.trim().isEmpty) {
                        showAamSnack(ctx, 'Indicá el motivo del retiro.', isError: true);
                        return;
                      }
                      Navigator.pop(ctx, (time, c[0].text.trim()));
                    },
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    if (result == null) return;
    final (t, reason) = result;
    try {
      await widget.api.precCreateEarlyDeparture(
        widget.studentId,
        time: '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}',
        reason: reason,
      );
      if (mounted) showAamSnack(context, 'Retiro registrado.');
      await _load();
      await widget.onChanged();
    } catch (e) {
      if (mounted) showAamSnack(context, e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = AamThemeController.instance;
    final items = _items;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null, // hay un botón por pestaña: sin animación compartida
        onPressed: _create,
        backgroundColor: AamColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.logout_rounded),
        label: const Text('Registrar retiro'),
      ),
      body: items == null
          ? (_error != null
                ? PrecEmpty(icon: Icons.error_outline_rounded, title: 'No se pudieron cargar los retiros', message: _error)
                : const Center(child: CircularProgressIndicator()))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                PrecWidth(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (items.isEmpty)
                        const PrecEmpty(
                          icon: Icons.directions_walk_rounded,
                          title: 'Sin retiros anticipados',
                          message: 'Para registrar un retiro, el alumno tiene que figurar presente ese día.',
                        )
                      else
                        for (final e in items)
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AamThemeController.instance.row,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: theme.border),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.logout_rounded, color: AamColors.info),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${capitalize(longDate(e.date))} · ${hhmm(e.time)}',
                                        style: theme.uiText(size: 14.5, weight: FontWeight.w700),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(e.reason, style: theme.uiText(size: 13.5, height: 1.4)),
                                      if (e.registeredBy.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          'Registrado por ${e.registeredBy}',
                                          style: theme.uiText(size: 12, color: theme.textSec),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

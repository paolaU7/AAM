import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aam_web/data/models/aam_models.dart';
import 'package:aam_web/data/services/aam_api_client.dart';
import 'package:aam_web/data/services/device_tools.dart';
import 'package:aam_web/data/services/download_helper.dart';
import 'package:aam_web/state/aam_controller.dart';
import 'package:aam_web/ui/panels/import_students_dialog.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Importar alumnos: vista previa con errores y confirmación', (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final confirms = <bool>[];
    final backend = MockClient((req) async {
      if (req.url.path == '/api/students/import') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        confirms.add(body['confirm'] as bool);
        final applied = body['confirm'] == true;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'course_name': '7mo 2da',
              'course_exists': false,
              'groups_to_create': ['A', 'B', 'C'],
              'rows': [
                {'row': 6, 'dni': '12345678', 'first_name': 'a', 'last_name': 'aa', 'group': 'A', 'action': 'create'},
                {'row': 7, 'dni': '12345679', 'first_name': 'b', 'last_name': 'bb', 'group': 'B', 'action': 'create'},
                {
                  'row': 8,
                  'dni': '123',
                  'first_name': 'c',
                  'last_name': 'cc',
                  'group': 'C',
                  'action': 'error',
                  'error': 'DNI inválido: tiene que tener entre 6 y 10 números, sin puntos ni espacios.',
                },
              ],
              'to_create': 2,
              'to_update': 0,
              'with_errors': 1,
              'applied': applied,
              'created': applied ? 2 : 0,
              'updated': 0,
              'apply_failures': [],
            }),
          ),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('[]', 200, headers: {'content-type': 'application/json'});
    });
    final ctrl =
        AamController(
            api: AamApiClient(baseUrl: 'http://fake', client: backend),
          )
          ..restoringSession = false
          ..currentUser = const AuthUser(id: 'u1', email: 'admin', fullName: 'Administrador', role: 'admin');

    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    final file = PickedFile('Curso con alumnos.csv', 'text/csv', Uint8List.fromList(utf8.encode('x')));
    showImportStudentsDialog(ctx, ctrl, file: file);
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Vista previa: 7mo 2da'), findsOneWidget);
    expect(find.text('Se va a crear el curso 7mo 2da'), findsOneWidget);
    expect(find.text('Se crean talleres: A, B, C'), findsOneWidget);
    expect(find.textContaining('DNI inválido'), findsOneWidget);
    expect(find.text('Importar 2 alumno(s)'), findsOneWidget);
    expect(confirms, [false], reason: 'la vista previa no guarda nada');

    await tester.tap(find.text('Importar 2 alumno(s)'));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(confirms, [false, true]);
    expect(find.text('Vista previa: 7mo 2da'), findsNothing);
    expect(find.textContaining('2 alumno(s) creado(s)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('La plantilla y la asistencia se descargan como Excel (.xlsx), no CSV', () async {
    final paths = <String>[];
    final api = AamApiClient(
      baseUrl: 'http://fake',
      client: MockClient((req) async {
        paths.add(req.url.path);
        return http.Response.bytes([0x50, 0x4B, 3, 4], 200, headers: {'content-type': xlsxMime});
      }),
    );
    final template = await api.downloadImportTemplate();
    final attendance = await api.downloadAttendanceXlsx(date: '2026-11-29');
    expect(template.sublist(0, 2), [0x50, 0x4B]); // zip = .xlsx
    expect(attendance.sublist(0, 2), [0x50, 0x4B]);
    expect(paths, ['/api/students/import/template.xlsx', '/api/attendance/export.xlsx']);
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aam_web/data/models/aam_models.dart';
import 'package:aam_web/data/services/aam_api_client.dart';
import 'package:aam_web/main.dart';
import 'package:aam_web/state/aam_controller.dart';

/// Backend falso en memoria: alcanza para los flujos de "crear" del panel.
MockClient fakeBackend() {
  final courses = <Map<String, dynamic>>[];
  final divisions = <int, int>{};
  final totems = <Map<String, dynamic>>[];
  final students = <Map<String, dynamic>>[];
  final accounts = <Map<String, dynamic>>[
    {'id': 'u1', 'username': 'admin', 'full_name': 'Administrador', 'role': 'admin', 'is_active': true, 'course_ids': []},
  ];
  http.Response json(Object body, [int code = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), code, headers: {'content-type': 'application/json'});

  return MockClient((req) async {
    final p = req.url.path;
    final m = req.method;
    if (m == 'GET' && p == '/api/dashboard/summary') {
      return json({
        'date': '2026-11-28',
        'total_students': students.length,
        'paired_students': 0,
        'present_count': 0,
        'late_count': 0,
        'absent_count': 0,
        'total_totems': 0,
        'online_totems': 0,
        'pairing_totems': 0,
        'course_breakdown': [],
        'recent_records': [],
      });
    }
    if (m == 'GET' && p == '/api/totems') return json(totems);
    if (m == 'POST' && p == '/api/totems') {
      final b = jsonDecode(req.body) as Map<String, dynamic>;
      final t = {
        'id': 't${totems.length + 1}',
        'name': b['name'],
        'location': b['location'],
        'api_key_prefix': 'aam_12345678',
        'is_revoked': false,
        'online': false,
        'mode': 'attendance',
        'timeout_seconds': 0,
        'today_scans': 0,
      };
      totems.add(t);
      return json({'totem': t, 'api_key': 'aam_1234567890abcdef'}, 201);
    }
    if (m == 'GET' && p == '/api/attendance') return json([]);
    if (m == 'GET' && p == '/api/settings') {
      return json({
        'institution_name': 'Escuela',
        'default_start_time': '07:30',
        'late_tolerance_minutes': 15,
        'absent_after_minutes': 60,
        'pairing_timeout_seconds': 600,
      });
    }
    if (m == 'GET' && p == '/api/courses') return json(courses);
    if (m == 'GET' && p == '/api/students') return json(students);
    if (m == 'GET' && p == '/api/accounts') return json(accounts);
    if (m == 'POST' && p == '/api/courses') {
      final b = jsonDecode(req.body) as Map<String, dynamic>;
      final c = {
        'id': 'c${courses.length + 1}',
        'name': '${b['year_level']}ro ${b['division']}ra',
        'year_level': b['year_level'],
        'division': '${b['division']}',
        'shift': 'morning',
        'start_time': '07:30',
        'late_tolerance_minutes': 15,
        'student_count': 0,
        'paired_count': 0,
        'workshop_group_count': 0,
      };
      courses.add(c);
      return json(c, 201);
    }
    if (m == 'POST' && p == '/api/students') {
      final b = jsonDecode(req.body) as Map<String, dynamic>;
      final s = {
        'id': 's${students.length + 1}',
        'first_name': b['first_name'],
        'last_name': b['last_name'],
        'dni': b['dni'],
        'course_id': b['course_id'],
        'course_name': '1ro 1ra',
        'is_active': true,
      };
      students.add(s);
      return json(s, 201);
    }
    if (m == 'POST' && p == '/api/accounts') {
      final b = jsonDecode(req.body) as Map<String, dynamic>;
      final a = {
        'id': 'u${accounts.length + 1}',
        'username': b['username'],
        'full_name': b['full_name'],
        'role': b['role'],
        'is_active': true,
        'course_ids': [],
      };
      accounts.add(a);
      return json(a, 201);
    }
    if (m == 'GET' && p == '/api/notices') return json([]);
    if (m == 'GET' && p == '/api/course-structure') {
      return json([
        for (var y = 1; y <= 7; y++) {'year': y, 'divisions': divisions[y] ?? 3},
      ]);
    }
    if (m == 'PUT' && p.startsWith('/api/course-structure/')) {
      final y = int.parse(p.split('/').last);
      divisions[y] = (jsonDecode(req.body) as Map<String, dynamic>)['divisions'] as int;
      return json({'year': y, 'divisions': divisions[y]});
    }
    if (m == 'PUT' && p.startsWith('/api/notices/') && p.endsWith('/status')) {
      return json({
        'id': p.split('/')[3],
        'sender_id': 'p1',
        'sender_name': 'Laura Gómez',
        'message': 'Mensaje completo del aviso',
        'created_at': DateTime.utc(2026, 11, 20, 13, 5).toIso8601String(),
        'read_at': DateTime.now().toUtc().toIso8601String(),
        'read_by': 'Administrador',
        'status': (jsonDecode(req.body) as Map<String, dynamic>)['status'],
        'status_updated_at': DateTime.now().toUtc().toIso8601String(),
        'status_by': 'Administrador',
      });
    }
    if (m == 'PUT' && p.startsWith('/api/notices/') && p.endsWith('/read')) {
      return json({
        'id': p.split('/')[3],
        'sender_id': 'p1',
        'sender_name': 'Laura Gómez',
        'message': 'Mensaje completo del aviso',
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'read_at': DateTime.now().toUtc().toIso8601String(),
        'read_by': 'Administrador',
      });
    }
    return json({'detail': 'no implementado en el backend falso: $m $p'}, 404);
  });
}

Future<AamController> pumpAuthenticatedApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  final ctrl =
      AamController(
          api: AamApiClient(baseUrl: 'http://fake', client: fakeBackend()),
        )
        ..restoringSession = false
        ..currentUser = const AuthUser(id: 'u1', email: 'admin', fullName: 'Administrador', role: 'admin');
  await tester.pumpWidget(AamApp(controller: ctrl));
  await tester.runAsync(ctrl.refreshAll);
  await tester.pumpAndSettle();
  return ctrl;
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
}

void expectNoException(WidgetTester tester) {
  final e = tester.takeException();
  if (e is FlutterError) {
    fail(e.toStringDeep());
  }
  expect(e, isNull);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Crear curso, alumno y cuenta no rompe el árbol de widgets', (tester) async {
    final ctrl = await pumpAuthenticatedApp(tester);

    // Curso
    await tester.tap(find.text('Alumnos y cursos').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Cursos ('));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear 1ro 1ra'));
    await settle(tester);
    expectNoException(tester);
    expect(ctrl.courses, hasLength(1));

    // Alumno
    await tester.tap(find.textContaining('Alumnos ('));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar alumno'));
    await tester.pumpAndSettle();
    final fields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
    await tester.enterText(fields.at(0), 'Ana');
    await tester.enterText(fields.at(1), 'Paz');
    await tester.enterText(fields.at(2), '40111222');
    await tester.tap(find.text('Crear'));
    await settle(tester);
    expectNoException(tester);
    expect(ctrl.students, hasLength(1));

    // Cuenta
    await tester.tap(find.text('Cuentas').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nueva cuenta').last); // tabla de Preceptores
    await tester.pumpAndSettle();
    final accFields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
    await tester.enterText(accFields.at(0), 'Laura Gómez');
    await tester.enterText(accFields.at(1), 'lgomez');
    await tester.enterText(accFields.at(2), 'clave-segura');
    await tester.tap(find.text('Crear cuenta'));
    await settle(tester);
    expectNoException(tester);
    expect(ctrl.accounts, hasLength(2));

    // Tótem
    await tester.tap(find.text('Tótems').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar Tótem'));
    await tester.pumpAndSettle();
    final totFields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
    await tester.enterText(totFields.at(0), 'Tótem Entrada');
    await tester.enterText(totFields.at(1), 'Hall');
    await tester.tap(find.text('Crear y generar API Key'));
    await settle(tester);
    expectNoException(tester);
    expect(find.textContaining('aam_1234567890abcdef'), findsOneWidget);
    await tester.tap(find.text('Entendido'));
    await settle(tester);
    expectNoException(tester);
    expect(ctrl.totems, hasLength(1));
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aam_web/core/theme/aam_theme.dart';
import 'package:aam_web/data/models/aam_models.dart';
import 'package:aam_web/data/services/aam_api_client.dart';
import 'package:aam_web/main.dart';
import 'package:aam_web/state/aam_controller.dart';

/// Backend falso del panel de preceptores.
MockClient fakePreceptorBackend() {
  final today = DateTime.now();
  final ymd = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
  final rows = <Map<String, dynamic>>[
    {
      'student_id': 's1',
      'first_name': 'Mateo',
      'last_name': 'Benítez',
      'dni': '47100201',
      'workshop_group_name': 'Taller A',
      'has_bracelet': true,
      'record_id': 'r1',
      'status': 'present',
      'source': 'nfc',
      'entry_timestamp': today.toUtc().toIso8601String(),
      'automatic': true,
      'modified_by': '',
      'early_departure_at': null,
    },
    {
      'student_id': 's2',
      'first_name': 'Valentina',
      'last_name': 'Rojas',
      'dni': '47100202',
      'workshop_group_name': '',
      'has_bracelet': false,
      'record_id': null,
      'status': 'absent',
      'source': '',
      'entry_timestamp': null,
      'automatic': false,
      'modified_by': '',
      'early_departure_at': null,
    },
  ];
  final notices = <Map<String, dynamic>>[];
  final course = {
    'id': 'c1',
    'name': '4to 1ra',
    'year_level': 4,
    'division': '1',
    'shift': 'morning',
    'start_time': '07:30',
    'late_tolerance_minutes': 10,
    'student_count': 2,
    'paired_count': 1,
    'workshop_group_count': 1,
  };
  Map<String, dynamic> day() {
    var p = 0, l = 0, a = 0;
    for (final r in rows) {
      if (r['status'] == 'present') {
        p++;
      } else if (r['status'] == 'late') {
        l++;
      } else {
        a++;
      }
    }
    return {
      'course_id': 'c1',
      'course_name': '4to 1ra',
      'date': ymd,
      'total': rows.length,
      'present': p,
      'late': l,
      'absent': a,
      'students': rows,
    };
  }

  http.Response json(Object body, [int code = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), code, headers: {'content-type': 'application/json'});

  return MockClient((req) async {
    final p = req.url.path;
    final m = req.method;
    if (m == 'GET' && p == '/api/preceptor/courses') {
      final d = day();
      return json({
        'date': ymd,
        'courses': [
          {
            ...course,
            'has_classes_today': true,
            'today_present': d['present'],
            'today_late': d['late'],
            'today_absent': d['absent'],
          },
        ],
      });
    }
    if (m == 'GET' && p == '/api/preceptor/courses/c1/attendance') return json(day());
    if (m == 'PUT' && p.startsWith('/api/preceptor/courses/c1/attendance/')) {
      final sid = p.split('/').last;
      final status = (jsonDecode(req.body) as Map<String, dynamic>)['status'];
      final r = rows.firstWhere((x) => x['student_id'] == sid);
      r['status'] = status;
      r['automatic'] = false;
      r['modified_by'] = 'Laura Gómez';
      r['record_id'] ??= 'r-$sid';
      if ((r['source'] as String).isEmpty) r['source'] = 'manual';
      return json(r);
    }
    if (m == 'GET' && p == '/api/preceptor/courses/c1/students') {
      return json([
        {
          'id': 's1',
          'first_name': 'Mateo',
          'last_name': 'Benítez',
          'dni': '47100201',
          'course_id': 'c1',
          'course_name': '4to 1ra',
          'nfc_uid': '04A1B2C3',
          'workshop_group_id': 'g1',
          'workshop_group_name': 'Taller A',
          'is_active': true,
        },
        {
          'id': 's2',
          'first_name': 'Valentina',
          'last_name': 'Rojas',
          'dni': '47100202',
          'course_id': 'c1',
          'course_name': '4to 1ra',
          'nfc_uid': null,
          'workshop_group_id': null,
          'workshop_group_name': '',
          'is_active': true,
        },
      ]);
    }
    if (m == 'GET' && p == '/api/preceptor/students/s1') {
      return json({
        'id': 's1',
        'first_name': 'Mateo',
        'last_name': 'Benítez',
        'dni': '47100201',
        'course_id': 'c1',
        'course_name': '4to 1ra',
        'nfc_uid': '04A1B2C3',
        'workshop_group_id': 'g1',
        'workshop_group_name': 'Taller A',
        'is_active': true,
        'birth_date': '2010-05-14',
        'is_repeating': false,
        'stats': {'from_date': ymd, 'present': 18, 'late': 2, 'absent': 1},
        'early_departures_count': 1,
        'certificates_count': 1,
      });
    }
    if (m == 'GET' && p == '/api/preceptor/students/s1/attendance') {
      return json([
        {
          'attendance_date': ymd,
          'status': 'present',
          'source': 'nfc',
          'entry_timestamp': today.toUtc().toIso8601String(),
          'totem_name': 'Puerta',
          'recorded_by_name': '',
        },
      ]);
    }
    if (m == 'GET' && p == '/api/preceptor/students/s1/certificates') {
      return json([
        {
          'id': 'm1',
          'start_date': ymd,
          'end_date': ymd,
          'notes': 'Reposo',
          'file_name': 'c.png',
          'has_file': true,
          'uploaded_by': 'Laura Gómez',
        },
      ]);
    }
    if (m == 'GET' && p == '/api/preceptor/students/s1/early-departures') {
      return json([
        {
          'id': 'e1',
          'date': ymd,
          'departure_time': today.toUtc().toIso8601String(),
          'reason': 'Turno médico',
          'registered_by': 'Laura Gómez',
        },
      ]);
    }
    if (m == 'GET' && p == '/api/me/profile') {
      return json({'id': 'p1', 'username': 'lgomez', 'full_name': 'Laura Gómez', 'role': 'operator', 'has_avatar': false});
    }
    if (m == 'PUT' && p == '/api/me/profile') {
      final name = (jsonDecode(req.body) as Map<String, dynamic>)['full_name'];
      return json({'id': 'p1', 'username': 'lgomez', 'full_name': name, 'role': 'operator', 'has_avatar': false});
    }
    if (m == 'GET' && p == '/api/preceptor/notices') return json(notices);
    if (m == 'POST' && p == '/api/preceptor/notices') {
      final msg = (jsonDecode(req.body) as Map<String, dynamic>)['message'];
      final n = {
        'id': 'n${notices.length + 1}',
        'sender_id': 'p1',
        'sender_name': 'Laura Gómez',
        'message': msg,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'read_at': null,
        'read_by': '',
      };
      notices.insert(0, n);
      return json(n, 201);
    }
    return json({'detail': 'no implementado: $m $p'}, 404);
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

void expectNoException(WidgetTester tester) {
  final e = tester.takeException();
  if (e is FlutterError) fail(e.toStringDeep());
  expect(e, isNull);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AamThemeController.instance.setDark(true, notify: false);
  });

  testWidgets('Preceptor: modo claro/oscuro desde Configuración, guardado por cuenta', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final ctrl =
        AamController(
            api: AamApiClient(baseUrl: 'http://fake', client: fakePreceptorBackend()),
          )
          ..restoringSession = false
          ..currentUser = const AuthUser(id: 'p1', email: 'lgomez', fullName: 'Laura Gómez', role: 'operator');
    await tester.pumpWidget(AamApp(controller: ctrl));
    await settle(tester);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Configuración'));
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Apariencia'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Estás usando el modo oscuro.'), findsOneWidget);
    await tester.ensureVisible(find.text('Modo claro'));
    await settle(tester);
    await tester.tap(find.text('Modo claro'));
    await settle(tester);
    expectNoException(tester);

    expect(AamThemeController.instance.isDark, isFalse);
    expect(ctrl.preceptorTab, 1, reason: 'sigue en Configuración después de cambiar el tema');
    expect(find.text('Estás usando el modo claro.'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('aam_light_mode_p1'), isTrue);

    // Al cerrar sesión vuelve el login oscuro; al volver a entrar se recupera su modo claro.
    await ctrl.logout();
    await settle(tester);
    expect(AamThemeController.instance.isDark, isTrue);
    expect(prefs.getBool('aam_light_mode_p1'), isTrue);
  });

  testWidgets('Panel de preceptores en celular: Hoy, asistencia, cursos y ficha', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final ctrl =
        AamController(
            api: AamApiClient(baseUrl: 'http://fake', client: fakePreceptorBackend()),
          )
          ..restoringSession = false
          ..currentUser = const AuthUser(id: 'p1', email: 'lgomez', fullName: 'Laura Gómez', role: 'operator');
    await tester.pumpWidget(AamApp(controller: ctrl));
    await settle(tester);
    expectNoException(tester);

    // Cursos es la pantalla principal: no existe la sección "Hoy".
    expect(find.text('Hola, Laura.'), findsOneWidget);
    expect(find.text('4to 1ra'), findsOneWidget);
    expect(find.widgetWithText(NavigationDestination, 'Hoy'), findsNothing);
    expect(find.widgetWithText(NavigationDestination, 'Cursos'), findsOneWidget);
    expect(find.widgetWithText(NavigationDestination, 'Configuración'), findsOneWidget);

    // Asistencia del curso.
    await tester.tap(find.text('Asistencia'));
    await settle(tester);
    expectNoException(tester);
    expect(find.text('Benítez, Mateo'), findsOneWidget);
    expect(find.text('Rojas, Valentina'), findsOneWidget);

    // Cambiar a Valentina (ausente) a Tarde desde la hoja inferior.
    await tester.tap(find.text('Rojas, Valentina'));
    await settle(tester);
    await tester.tap(find.text('Tarde').last);
    await settle(tester);
    expectNoException(tester);
    expect(find.textContaining('Cargado por Laura Gómez'), findsOneWidget);

    // Volver y entrar a los alumnos del curso.
    await tester.pageBack();
    await settle(tester);
    await tester.tap(find.text('Alumnos'));
    await settle(tester);
    expectNoException(tester);

    // Búsqueda por apellido y ficha.
    await tester.enterText(find.byType(TextField), 'beni');
    await tester.pump();
    expect(find.text('Benítez, Mateo'), findsOneWidget);
    expect(find.text('Rojas, Valentina'), findsNothing);
    await tester.tap(find.text('Benítez, Mateo'));
    await settle(tester);
    expectNoException(tester);
    expect(find.text('Mateo Benítez'), findsOneWidget);
    expect(find.text('Pulsera'), findsOneWidget);

    for (final tab in ['Asistencia', 'Certificados', 'Retiros']) {
      await tester.tap(find.text(tab));
      await settle(tester);
      expectNoException(tester);
    }
    expect(find.text('Turno médico'), findsOneWidget);

    // Configuración: perfil, vinculación y avisos.
    await tester.pageBack();
    await settle(tester);
    await tester.pageBack();
    await settle(tester);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Configuración'));
    await settle(tester);
    expectNoException(tester);
    expect(find.text('Perfil personal'), findsOneWidget);
    expect(find.text('Vinculación SUBE - Alumno'), findsOneWidget);
    expect(find.text('Avisos a Dirección'), findsOneWidget);

    // Activar el modo vinculación: queda indicado arriba y se puede desactivar.
    expect(find.text('Vinculando'), findsNothing);
    await tester.ensureVisible(find.text('Modo vinculación desactivado'));
    await tester.pump();
    await tester.tap(find.text('Modo vinculación desactivado'));
    await settle(tester);
    expect(find.text('Modo vinculación ACTIVO'), findsOneWidget);
    expect(find.text('Vinculando'), findsOneWidget);
    await tester.ensureVisible(find.text('Modo vinculación ACTIVO'));
    await tester.pump();
    await tester.tap(find.text('Modo vinculación ACTIVO'));
    await settle(tester);
    expect(find.text('Vinculando'), findsNothing);

    // Enviar un aviso a Dirección.
    final msgField = find.widgetWithText(TextField, 'Mensaje');
    await tester.ensureVisible(msgField);
    await tester.enterText(msgField, 'Mañana falta el preceptor del turno tarde.');
    await tester.tap(find.text('Enviar a Dirección'));
    await settle(tester);
    expectNoException(tester);
    expect(find.text('Mañana falta el preceptor del turno tarde.'), findsOneWidget);
  });
}

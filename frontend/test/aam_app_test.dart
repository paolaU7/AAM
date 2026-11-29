import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aam_web/data/models/aam_models.dart';
import 'package:aam_web/main.dart';
import 'package:aam_web/state/aam_controller.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Login screen renders AAM branding and demo actions', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final ctrl = AamController()..restoringSession = false;
    await tester.pumpWidget(AamApp(controller: ctrl));
    await tester.pump();

    expect(find.bySemanticsLabel('AAM'), findsWidgets);
    expect(find.text('Hola, equipo.'), findsOneWidget);
    expect(find.text('Ingresar a AAM'), findsOneWidget);
    expect(find.text('Acceso rápido de desarrollo'), findsNothing);
  });

  testWidgets('Authenticated shell switches across all 5 operational panels without overflow', (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final ctrl = AamController()
      ..restoringSession = false
      ..currentUser = const AuthUser(id: '1', email: 'admin@aam.edu.ar', fullName: 'Dirección AAM', role: 'admin')
      ..settings = const SchoolSettings(
        institutionName: 'Escuela Técnica AAM',
        defaultStartTime: '07:30',
        lateToleranceMinutes: 15,
        absentAfterMinutes: 60,
        pairingTimeoutSeconds: 600,
      )
      ..totems = [
        Totem(
          id: 't1',
          name: 'Tótem Hall Principal',
          location: 'Planta Baja',
          apiKeyPrefix: 'aam_dev_tote',
          isRevoked: false,
          online: true,
          mode: 'pairing',
          timeoutSeconds: 300,
          todayScans: 4,
        ),
      ]
      ..courses = [
        const Course(
          id: 'c1',
          name: '4° 1° Programación',
          shift: 'morning',
          yearLevel: 4,
          division: '1',
          startTime: '07:30',
          lateToleranceMinutes: 15,
          studentCount: 1,
          pairedCount: 0,
        ),
      ]
      ..students = [
        const Student(
          id: 's1',
          firstName: 'Camila',
          lastName: 'Sosa',
          dni: '47100204',
          courseId: 'c1',
          courseName: '4° 1° Programación',
        ),
      ]
      ..summary = const DashboardSummary(
        date: '2026-11-27',
        totalStudents: 1,
        pairedStudents: 0,
        presentCount: 0,
        lateCount: 0,
        absentCount: 0,
        totalTotems: 1,
        onlineTotems: 1,
        pairingTotems: 1,
        courseBreakdown: [],
        recentRecords: [],
      );

    await tester.pumpWidget(AamApp(controller: ctrl));
    await tester.pump();

    expect(find.text('Hola, Dirección.'), findsOneWidget);
    expect(find.text('Tótem Hall Principal'), findsWidgets);

    // La sección de Vinculación NFC ya no está en el panel de administración.
    expect(find.text('Vinculación NFC'), findsNothing);
    expect(find.text('Abrir Vinculación'), findsNothing);

    await tester.tap(find.text('Tótems'));
    await tester.pump();
    expect(find.text('Tótems y credenciales'), findsOneWidget);

    await tester.tap(find.text('Asistencia'));
    await tester.pump();
    expect(find.text('Exportar Excel'), findsOneWidget);
    expect(find.text('Carga Manual'), findsNothing);

    await tester.tap(find.text('Alumnos y cursos').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Importar desde Excel'), findsOneWidget);
    expect(find.text('Agregar alumno'), findsOneWidget);
    expect(find.text('Sin taller'), findsOneWidget);
    await tester.tap(find.textContaining('Cursos ('));
    await tester.pump();
    expect(find.text('Cursos por año'), findsOneWidget);
    expect(find.text('4.º año'), findsOneWidget);
    expect(find.byTooltip('Talleres'), findsOneWidget);

    await tester.tap(find.text('Cuentas').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Dirección'), findsOneWidget);
    expect(find.text('Preceptores'), findsOneWidget);

    await tester.tap(find.text('Ajustes').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Reglas de asistencia'), findsOneWidget);
  });
}

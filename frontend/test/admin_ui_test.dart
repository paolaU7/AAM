import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aam_web/core/theme/aam_theme.dart';
import 'package:aam_web/data/models/aam_models.dart';
import 'package:aam_web/data/models/preceptor_models.dart';
import 'package:aam_web/data/services/aam_api_client.dart';
import 'package:aam_web/main.dart';
import 'package:aam_web/state/aam_controller.dart';

import 'create_flow_test.dart' show fakeBackend;

Totem _totem(String id, String name, String location) => Totem(
  id: id,
  name: name,
  location: location,
  apiKeyPrefix: 'aam_${id}_xx',
  isRevoked: false,
  online: true,
  mode: 'attendance',
  timeoutSeconds: 0,
  todayScans: 0,
);

Future<AamController> pumpAdmin(WidgetTester tester, {Size size = const Size(1440, 1000)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  final ctrl =
      AamController(
          api: AamApiClient(baseUrl: 'http://fake', client: fakeBackend()),
        )
        ..restoringSession = false
        ..currentUser = const AuthUser(id: 'u1', email: 'admin', fullName: 'Administrador', role: 'admin')
        ..totems = [_totem('t1', 'Tótem Entrada', 'Hall'), _totem('t2', 'Tótem Taller', 'Playón')]
        ..accounts = [
          const Account(id: 'u1', username: 'admin', fullName: 'Administrador', role: 'admin', isActive: true, courseIds: []),
          const Account(id: 'u2', username: 'prece', fullName: 'Laura Gómez', role: 'operator', isActive: true, courseIds: []),
          const Account(id: 'u3', username: 'mruiz', fullName: 'Mario Ruiz', role: 'operator', isActive: true, courseIds: []),
        ];
  await tester.pumpWidget(AamApp(controller: ctrl));
  await tester.pump();
  return ctrl;
}

/// Avanza la UI sin pumpAndSettle (el indicador "en línea" de los tótems late siempre).
Future<void> settleUi(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> go(WidgetTester tester, String section) async {
  await tester.tap(find.text(section).first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AamThemeController.instance.setDark(true, notify: false);
  });

  testWidgets('El menú lateral no tiene cerrar sesión ni datos del usuario', (tester) async {
    await pumpAdmin(tester);
    expect(find.byTooltip('Cerrar sesión'), findsNothing);
    expect(find.text('Cerrar sesión'), findsNothing); // solo aparece al abrir el popup del perfil
    await tester.tap(find.byTooltip('Cuenta'));
    await settleUi(tester);
    expect(find.text('Cerrar sesión'), findsOneWidget);
  });

  testWidgets('El selector de tema cambia el modo y guarda la preferencia', (tester) async {
    final ctrl = await pumpAdmin(tester);
    expect(AamThemeController.instance.isDark, isTrue);

    await tester.tap(find.byTooltip('Cuenta'));
    await settleUi(tester);
    expect(find.text('Modo oscuro'), findsOneWidget);
    expect(find.text('Modo claro'), findsOneWidget);
    await tester.tap(find.text('Modo claro'));
    await settleUi(tester);

    expect(ctrl.adminLightMode, isTrue);
    expect(AamThemeController.instance.isDark, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('aam_admin_light_mode'), isTrue);

    // El tema activo queda marcado en el menú.
    await tester.tap(find.byTooltip('Cuenta'));
    await settleUi(tester);
    final check = find.descendant(
      of: find.ancestor(of: find.text('Modo claro'), matching: find.byType(Row)).first,
      matching: find.byIcon(Icons.check_rounded),
    );
    expect(check, findsOneWidget);
    await tester.tap(find.text('Modo oscuro'));
    await settleUi(tester);
    expect(AamThemeController.instance.isDark, isTrue);
    expect(prefs.getBool('aam_admin_light_mode'), isFalse);
  });

  testWidgets('El modo claro no se aplica al panel de preceptores', (tester) async {
    SharedPreferences.setMockInitialValues({'aam_admin_light_mode': true});
    final ctrl = await pumpAdmin(tester);
    ctrl.adminLightMode = true;
    ctrl.currentUser = const AuthUser(id: 'u2', email: 'prece', fullName: 'Laura Gómez', role: 'operator');
    ctrl.notifyListeners();
    await tester.pump();
    expect(AamThemeController.instance.isDark, isTrue);
  });

  testWidgets('La lupa busca en los datos de la sección y no aparece donde no corresponde', (tester) async {
    final ctrl = await pumpAdmin(tester);
    // Inicio no tiene lupa.
    expect(find.widgetWithIcon(TextField, Icons.search_rounded), findsNothing);

    await go(tester, 'Tótems');
    final search = find.widgetWithIcon(TextField, Icons.search_rounded);
    expect(search, findsOneWidget);
    expect(find.text('Tótem Entrada'), findsOneWidget);
    expect(find.text('Tótem Taller'), findsOneWidget);
    await tester.enterText(search, 'tall');
    await tester.pump();
    expect(ctrl.searchQuery, 'tall');
    expect(find.text('Tótem Entrada'), findsNothing);
    expect(find.text('Tótem Taller'), findsOneWidget);
    // Buscar por ubicación también funciona.
    await tester.enterText(search, 'hall');
    await tester.pump();
    expect(find.text('Tótem Entrada'), findsOneWidget);
    expect(find.text('Tótem Taller'), findsNothing);

    // Al cambiar de sección la búsqueda se limpia; Ajustes no tiene lupa.
    await go(tester, 'Ajustes');
    expect(ctrl.searchQuery, isEmpty);
    expect(find.widgetWithIcon(TextField, Icons.search_rounded), findsNothing);
  });

  testWidgets('Cuentas: dos tablas lado a lado, cada una con su búsqueda', (tester) async {
    await pumpAdmin(tester);
    await go(tester, 'Cuentas');
    final dir = tester.getTopLeft(find.text('Dirección'));
    final pre = tester.getTopLeft(find.text('Preceptores'));
    expect(dir.dy, pre.dy, reason: 'las dos tablas deben estar a la misma altura');
    expect(dir.dx < pre.dx, isTrue, reason: 'Dirección a la izquierda');
    expect(find.byType(DataTable), findsNWidgets(2));

    final preSearch = find.widgetWithText(TextField, 'Buscar preceptor, usuario o curso…');
    await tester.enterText(preSearch, 'mario');
    await tester.pump();
    expect(find.text('Mario Ruiz'), findsOneWidget);
    expect(find.text('Laura Gómez'), findsNothing);
    expect(find.text('Administrador'), findsWidgets, reason: 'la tabla de dirección no se filtra');
  });

  testWidgets('Cuentas en pantalla chica: las tablas se apilan', (tester) async {
    await pumpAdmin(tester, size: const Size(900, 1400));
    await tester.tap(find.byIcon(Icons.menu_rounded));
    await settleUi(tester);
    await go(tester, 'Cuentas');
    await settleUi(tester);
    final dir = tester.getTopLeft(find.text('Dirección'));
    final pre = tester.getTopLeft(find.text('Preceptores'));
    expect(pre.dy > dir.dy, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dirección recibe el aviso de un preceptor en la campana y lo lee completo', (tester) async {
    final ctrl = await pumpAdmin(tester);
    ctrl.notices = [
      Notice(
        id: 'n1',
        senderId: 'p1',
        senderName: 'Laura Gómez',
        message: 'Mensaje completo del aviso',
        createdAt: DateTime.now(),
        readAt: null,
        readBy: '',
      ),
    ];
    ctrl.notifyListeners();
    await settleUi(tester);
    expect(ctrl.unreadNotices, 1);
    expect(find.text('1'), findsWidgets); // contador en la campana

    await tester.tap(find.byTooltip('Notificaciones'));
    await settleUi(tester);
    expect(find.text('El preceptor Laura Gómez ha enviado un nuevo aviso'), findsOneWidget);
    await tester.tap(find.text('El preceptor Laura Gómez ha enviado un nuevo aviso'));
    await settleUi(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settleUi(tester);
    expect(find.text('Mensaje completo del aviso'), findsOneWidget);
    expect(ctrl.unreadNotices, 0, reason: 'al abrirlo queda marcado como leído');
    await tester.tap(find.text('Cerrar'));
    await settleUi(tester);
    expect(tester.takeException(), isNull);
  });
}

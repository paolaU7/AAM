import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aam_web/core/theme/aam_theme.dart';
import 'package:aam_web/data/models/aam_models.dart';
import 'package:aam_web/data/models/preceptor_models.dart';
import 'package:aam_web/data/services/aam_api_client.dart';
import 'package:aam_web/main.dart';
import 'package:aam_web/core/widgets/aam_widgets.dart';
import 'package:aam_web/state/aam_controller.dart';
import 'package:aam_web/ui/shared/account_avatar.dart';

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
          const Account(
            id: 'u1',
            username: 'admin',
            fullName: 'Administrador',
            role: 'admin',
            isActive: true,
            courseIds: [],
          ),
          const Account(
            id: 'u2',
            username: 'prece',
            fullName: 'Laura Gómez',
            role: 'operator',
            isActive: true,
            courseIds: [],
          ),
          const Account(
            id: 'u3',
            username: 'mruiz',
            fullName: 'Mario Ruiz',
            role: 'operator',
            isActive: true,
            courseIds: [],
          ),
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

    expect(ctrl.lightMode, isTrue);
    expect(AamThemeController.instance.isDark, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('aam_light_mode_u1'), isTrue);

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
    expect(prefs.getBool('aam_light_mode_u1'), isFalse);
  });

  testWidgets('Cada cuenta guarda su propio tema (no se comparte entre usuarios)', (tester) async {
    final ctrl = await pumpAdmin(tester);
    await ctrl.setLightMode(true);
    await tester.pump();
    expect(AamThemeController.instance.isDark, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('aam_light_mode_u1'), isTrue);
    expect(prefs.getBool('aam_light_mode_u2'), isNull, reason: 'el preceptor conserva su propia preferencia');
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
    expect(find.text('El preceptor Laura Gómez ha enviado un nuevo aviso'), findsNWidgets(2)); // campana + Inicio
    await tester.tap(find.text('El preceptor Laura Gómez ha enviado un nuevo aviso').last);
    await settleUi(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settleUi(tester);
    expect(find.text('Mensaje completo del aviso'), findsOneWidget);
    expect(ctrl.unreadNotices, 0, reason: 'al abrirlo queda marcado como leído');
    await tester.tap(find.text('Cerrar'));
    await settleUi(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Estados de avisos: "A tener en cuenta" va a Inicio en amarillo; ignorar lo saca', (tester) async {
    final ctrl = await pumpAdmin(tester);
    Notice notice(String id, String status, String msg) => Notice(
      id: id,
      senderId: 'p1',
      senderName: 'Laura Gómez',
      message: msg,
      createdAt: DateTime.utc(2026, 11, 20, 13, 5),
      readAt: null,
      readBy: '',
      status: status,
    );
    ctrl.notices = [
      notice('n1', 'pending', 'Mensaje completo del aviso'),
      notice('n2', 'resolved', 'Aviso ya resuelto'),
      notice('n3', 'ignored', 'Aviso ignorado'),
    ];
    ctrl.notifyListeners();
    await settleUi(tester);
    // Resueltos e ignorados no aparecen en Inicio.
    expect(find.text('Aviso ya resuelto'), findsNothing);
    expect(find.text('Aviso ignorado'), findsNothing);
    expect(find.text('Avisos pendientes de revisión (1)'), findsOneWidget);

    // La campana muestra solo los pendientes.
    await tester.tap(find.byTooltip('Notificaciones'));
    await settleUi(tester);
    expect(find.text('El preceptor Laura Gómez ha enviado un nuevo aviso'), findsNWidgets(2)); // campana + Inicio
    await tester.tap(find.text('El preceptor Laura Gómez ha enviado un nuevo aviso').last);
    await settleUi(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settleUi(tester);
    expect(find.text('Pendiente'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'A tener en cuenta'));
    await settleUi(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settleUi(tester);

    expect(ctrl.notices.length, 3, reason: 'cambiar el estado nunca duplica el aviso');
    expect(ctrl.notices.firstWhere((n) => n.id == 'n1').status, 'noted');
    expect(ctrl.pendingNotices, isEmpty);
    // Inicio: tarjeta amarilla con nombre, fecha y mensaje completo.
    expect(find.text('Avisos a tener en cuenta'), findsOneWidget);
    expect(find.text('Laura Gómez'), findsWidgets);
    expect(find.text('Mensaje completo del aviso'), findsOneWidget);
    expect(find.textContaining('20/11/2026'), findsWidgets);

    // Se puede volver a cambiar: Ignorar lo saca de Inicio sin borrarlo.
    await tester.tap(find.byTooltip('Cambiar estado'));
    await settleUi(tester);
    await tester.tap(find.text('Ignorado').last);
    await settleUi(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settleUi(tester);
    expect(find.text('Avisos a tener en cuenta'), findsNothing);
    expect(find.text('Mensaje completo del aviso'), findsNothing);
    expect(ctrl.notices.length, 3);
    expect(ctrl.notices.firstWhere((n) => n.id == 'n1').status, 'ignored');

    // Resueltos e ignorados salen de las notificaciones (campana y bandeja).
    await tester.tap(find.byTooltip('Notificaciones'));
    await settleUi(tester);
    expect(find.text('El preceptor Laura Gómez ha enviado un nuevo aviso'), findsNothing);
    await tester.tap(find.text('Ver todos los avisos (0)'));
    await settleUi(tester);
    expect(find.text('No hay avisos pendientes ni a tener en cuenta.'), findsOneWidget);
    expect(find.text('Aviso ya resuelto'), findsNothing);
    expect(find.text('Aviso ignorado'), findsNothing);
    await tester.tap(find.text('Cerrar'));
    await settleUi(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Alumnos: filtros por año, división y grupo de taller, combinables y con limpiar', (tester) async {
    final ctrl = await pumpAdmin(tester);
    Course course(String id, int y, int d) => Course(
      id: id,
      name: '$y.$d',
      shift: '',
      yearLevel: y,
      division: '$d',
      startTime: '07:30',
      lateToleranceMinutes: 10,
      studentCount: 0,
      pairedCount: 0,
    );
    Student st(String id, String last, String courseId, String group) => Student(
      id: id,
      firstName: 'Ana',
      lastName: last,
      dni: id,
      courseId: courseId,
      courseName: courseId,
      workshopGroupName: group,
      workshopGroupId: group.isEmpty ? null : 'g-$group',
    );
    ctrl.courses = [course('c11', 1, 1), course('c12', 1, 2), course('c41', 4, 1)];
    ctrl.workshopGroups['c11'] = const [
      WorkshopGroup(id: 'g1', courseId: 'c11', label: 'A', name: 'Taller A', studentCount: 1),
      WorkshopGroup(id: 'g2', courseId: 'c11', label: 'B', name: 'Taller B', studentCount: 0),
    ];
    ctrl.students = [
      st('1', 'Alfa', 'c11', 'Taller A'),
      st('2', 'Bravo', 'c11', ''),
      st('3', 'Charlie', 'c12', 'Taller C'),
      st('4', 'Delta', 'c41', 'Taller A'),
    ];
    ctrl.notifyListeners();
    await go(tester, 'Alumnos y cursos');
    String visible() =>
        ['Alfa', 'Bravo', 'Charlie', 'Delta'].where((n) => find.text('Ana $n').evaluate().isNotEmpty).join(',');
    expect(visible(), 'Alfa,Bravo,Charlie,Delta');
    expect(find.text('4 alumnos'), findsOneWidget);

    Future<void> pick(String label, String option) async {
      await tester.tap(
        find.byWidgetPredicate((w) => w is DropdownButtonFormField && (w.decoration.labelText == label)).first,
      );
      await settleUi(tester);
      await tester.tap(find.text(option).last);
      await settleUi(tester);
    }

    await pick('Año', '1.º año');
    expect(visible(), 'Alfa,Bravo,Charlie');
    await pick('División', '1.ª división');
    expect(visible(), 'Alfa,Bravo');
    // Con un curso elegido se ofrecen sus grupos (también los vacíos) y "Sin grupo".
    await tester.tap(
      find.byWidgetPredicate((w) => w is DropdownButtonFormField && w.decoration.labelText == 'Grupo de taller'),
    );
    await settleUi(tester);
    expect(find.text('Taller B'), findsWidgets);
    expect(find.text('Taller C'), findsNothing);
    await tester.tap(find.text('Sin grupo asignado').last);
    await settleUi(tester);
    expect(visible(), 'Bravo');
    expect(find.text('Mostrando 1 de 4 alumnos'), findsOneWidget);

    await tester.tap(find.text('Limpiar filtros'));
    await settleUi(tester);
    expect(visible(), 'Alfa,Bravo,Charlie,Delta');

    // Solo grupo (sin año): Taller A de todos los cursos.
    await pick('Grupo de taller', 'Taller A');
    expect(visible(), 'Alfa,Delta');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cursos: divisiones por año (mínimo 3) y crear el curso de una división nueva', (tester) async {
    final ctrl = await pumpAdmin(tester);
    await go(tester, 'Alumnos y cursos');
    await tester.tap(find.textContaining('Cursos ('));
    await settleUi(tester);
    expect(find.text('1.º año'), findsOneWidget);
    expect(find.text('7.º año'), findsOneWidget);
    expect(find.text('3 divisiones'), findsNWidgets(7));
    expect(find.text('Crear 1ro 3ra'), findsOneWidget);
    expect(find.text('Crear 1ro 4ta'), findsNothing);

    // No se puede bajar de 3.
    final minus = find.ancestor(of: find.byTooltip('Quitar una división').first, matching: find.byType(IconButton));
    expect(tester.widget<IconButton>(minus).onPressed, isNull);

    // Sumar una división a 1.º año: aparece la división 4 para crear.
    await tester.tap(find.byTooltip('Agregar una división').first);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await settleUi(tester);
    expect(ctrl.divisionsByYear[1], 4);
    expect(find.text('4 divisiones'), findsOneWidget);
    expect(find.text('Crear 1ro 4ta'), findsOneWidget);

    await tester.ensureVisible(find.text('Crear 1ro 4ta'));
    await tester.tap(find.text('Crear 1ro 4ta'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settleUi(tester);
    expect(ctrl.courses.any((c) => c.yearLevel == 1 && c.division == '4'), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cuentas: las dos tablas tienen el mismo ancho, alineadas, y muestran la foto o un avatar', (
    tester,
  ) async {
    await pumpAdmin(tester);
    await go(tester, 'Cuentas');
    final cards = find.ancestor(of: find.byType(DataTable), matching: find.byType(AamCard));
    expect(cards, findsNWidgets(2));
    final a = tester.getRect(cards.at(0));
    final b = tester.getRect(cards.at(1));
    expect(a.width, closeTo(b.width, 0.5), reason: 'mismo ancho');
    expect(a.top, closeTo(b.top, 0.5), reason: 'alineadas');
    expect(find.byType(AccountAvatar), findsNWidgets(3 + 1), reason: '3 cuentas + el avatar del perfil arriba');
    expect(find.text('Nueva cuenta'), findsNWidgets(2));
  });

  testWidgets('Tótems: sin herramientas de vinculación ni cartel de firmware', (tester) async {
    await pumpAdmin(tester);
    await go(tester, 'Tótems');
    expect(find.text('Simular Escaneo'), findsNothing);
    expect(find.text('Modo Vinculación'), findsNothing);
    expect(find.textContaining('Aprovisionamiento'), findsNothing);
    expect(find.textContaining('AAM-Setup (192.168.4.1)'), findsNothing);
    expect(find.text('Cambiar clave de conexión'), findsNWidgets(2));
  });

  testWidgets('El menú de perfil permite cambiar la foto', (tester) async {
    await pumpAdmin(tester);
    await tester.tap(find.byTooltip('Cuenta'));
    await settleUi(tester);
    expect(find.text('Cambiar foto de perfil'), findsOneWidget);
  });
}

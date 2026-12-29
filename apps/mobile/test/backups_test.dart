import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/widgets/title_bar.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/backups/backup_files.dart';
import 'package:money_manager/features/backups/backup_repository.dart';
import 'package:money_manager/features/backups/backups_screen.dart';
import 'package:money_manager/features/backups/import_backup_screen.dart';
import 'package:money_manager/features/backups/last_backup.dart';
import 'package:money_manager/features/backups/movements_sheet.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:money_manager/features/home/home_screen.dart';

import 'widget_test.dart' show FakeAuth, FakeFinance;
import 'more_screen_test.dart' show loadFonts;
import 'navigation_test.dart' show ViewerFinance;

const space = Workspace(
  id: 'space',
  name: 'Personal',
  currency: 'HNL',
  role: 'owner',
);
Map<String, dynamic> previewData() => {
  'previewId': 'preview',
  'expiresAt': DateTime.now()
      .add(const Duration(minutes: 15))
      .toUtc()
      .toIso8601String(),
  'accounts': <Map<String, dynamic>>[],
  'categories': <Map<String, dynamic>>[],
  'samples': <Map<String, dynamic>>[],
  'warnings': <String>[],
  'movementCount': 0,
  'existingWorkspaceId': null,
};

/// Un respaldo de Pisto como el que manda el servidor, con lo justo.
Uint8List pistoBackup({
  String name = 'Casa',
  List<Map<String, dynamic>> movements = const [],
}) => Uint8List.fromList(
  utf8.encode(
    jsonEncode({
      'format': 'pisto',
      'version': 1,
      'workspace': {'name': name, 'baseCurrency': 'HNL'},
      'accounts': [
        {'id': 'cash', 'name': 'Efectivo', 'currency': 'HNL'},
        {'id': 'bank', 'name': 'BAC, ahorro', 'currency': 'HNL'},
      ],
      'categories': [
        {'id': 'food', 'name': 'Comida', 'kind': 'expense'},
      ],
      'movements': movements,
    }),
  ),
);

class Files implements BackupFiles {
  BackupFile? file = BackupFile('synthetic.pisto.json', pistoBackup());
  bool saved = false;
  int saves = 0;
  final names = <String>[];
  Uint8List? written;
  @override
  Future<BackupFile?> pick() async => file;
  @override
  Future<bool> save(String name, Uint8List bytes) async {
    saves++;
    names.add(name);
    written = bytes;
    return saved;
  }
}

class Backups implements BackupRepository {
  int previews = 0, confirms = 0, exports = 0;
  final names = <String>[], offsets = <String>[];

  /// Lo que falla al confirmar, en orden; después, sale bien.
  final failures = <Object>[];
  Object? previewFails;
  Completer<Uint8List>? exporting;
  Completer<String>? confirming;
  Completer<void>? reading;
  Uint8List exported = pistoBackup();

  /// Lo que trae el respaldo, además de lo mínimo.
  Map<String, dynamic> contents = {};
  DateTime Function() clock = DateTime.now;
  @override
  Future<BackupPreview> preview(
    String workspace,
    BackupFile file,
    String offset,
  ) async {
    previews++;
    offsets.add(offset);
    if (reading case final pending?) await pending.future;
    if (previewFails case final error?) throw error;
    return BackupPreview({
      ...previewData(),
      ...contents,
      'previewId': 'preview-$previews',
    }, receivedAt: clock());
  }

  final confirmed = <String>[];
  @override
  Future<String> confirm(String workspace, String preview, String name) async {
    confirms++;
    names.add(name);
    confirmed.add(preview);
    if (confirming case final pending?) return pending.future;
    if (failures.isNotEmpty) throw failures.removeAt(0);
    return 'restored';
  }

  @override
  Future<Uint8List> export(String workspace) async {
    exports++;
    return exporting == null ? exported : exporting!.future;
  }
}

class RestoredFinance extends FakeFinance {
  RestoredFinance(this.backups);
  final Backups backups;
  @override
  Future<List<Workspace>> workspaces() async => [
    space,
    if (backups.confirms > 0 || backups.contents.isNotEmpty)
      const Workspace(
        id: 'restored',
        name: 'Casa',
        currency: 'HNL',
        role: 'owner',
      ),
  ];
}

const gone = ApiException(
  'Vista previa inválida o caducada. Selecciona el respaldo nuevamente.',
  status: 400,
);
const noAnswer = ApiException('No pudimos conectar.');

/// Dos cuentas y dos movimientos, uno sin nota.
Map<String, dynamic> twoAccounts({int accounts = 2}) => {
  'movementCount': 2,
  'accounts': [
    for (var i = 0; i < accounts; i++)
      {
        'id': 'a$i',
        'name': i == 0 ? 'BAC' : 'Cuenta $i',
        'currency': 'HNL',
        'expectedMinor': i == 0 ? '1845000' : '${(i + 1) * 100}',
        'archived': i == 1,
      },
  ],
  'categories': [
    {'id': 'c', 'name': 'Comida', 'kind': 'expense', 'archived': false},
  ],
  'samples': [
    {
      'accountId': 'a0',
      'kind': 'expense',
      'amountMinor': '45000',
      'occurredAt': '2026-10-09T18:00:00.000Z',
      'note': 'Súper',
    },
    {
      'accountId': 'a0',
      'kind': 'income',
      'amountMinor': '9900',
      'occurredAt': '2026-10-10T18:00:00.000Z',
      'note': '',
    },
  ],
};

void main() {
  Future<void> open(
    WidgetTester tester,
    Backups backups,
    Files files, {
    UsageStore? usage,
    DateTime Function()? clock,
    List<Workspace> spaces = const [space],
    Workspace workspace = space,
    PrivacyController? privacy,
    ValueChanged<Object?>? onClosed,
    Size size = const Size(390, 844),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = MaterialApp(
      theme: pistoTheme(Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              final result = await Navigator.of(context).push<Object>(
                MaterialPageRoute(
                  builder: (_) => PistoPage(
                    child: BackupsScreen(
                      workspace: workspace,
                      repository: backups,
                      files: files,
                      usage: usage ?? MemoryUsageStore(),
                      spaces: spaces,
                      clock: clock,
                    ),
                  ),
                ),
              );
              onClosed?.call(result);
            },
            child: const Text('Abrir'),
          ),
        ),
      ),
    );
    // De cero, aunque ya hubiera otra abierta.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      privacy == null ? app : PrivacyScope(controller: privacy, child: app),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    if (find.text(label).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.text(label),
        120,
        scrollable: find.byType(Scrollable).last,
      );
    }
    // Centrado: pegado al borde quedaría bajo la barra del título.
    await Scrollable.ensureVisible(
      tester.element(find.text(label)),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  /// Hasta la revisión del archivo.
  Future<void> bring(WidgetTester tester) async {
    await tap(tester, 'Traer un respaldo');
    await tap(tester, 'Elegir archivo');
  }

  String nameField(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  for (final viewer in [false, true]) {
    testWidgets(
      'Más reaches export and import through Respaldos; viewer=$viewer',
      (tester) async {
        final auth = FakeAuth('user');
        final session = SessionController(auth),
            theme = ThemeController(persist: false);
        final backups = Backups();
        await tester.pumpWidget(
          MoneyManagerApp(
            session: session,
            theme: theme,
            repository: viewer ? ViewerFinance() : RestoredFinance(backups),
            backups: backups,
            backupFiles: Files(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(PistoNavBar),
            matching: find.byTooltip('Más'),
          ),
        );
        await tester.pumpAndSettle();
        await tap(tester, 'Respaldos');
        expect(find.byType(BackupsScreen), findsOneWidget);
        expect(find.text('Guardar respaldo'), findsOneWidget);
        // Quien solo mira el espacio puede guardar una copia, no traer otra.
        if (viewer) {
          expect(find.text('Exportar a Excel'), findsOneWidget);
          expect(find.text('Traer un respaldo'), findsNothing);
        } else {
          await bring(tester);
          expect(find.byType(ImportBackupScreen), findsOneWidget);
          await tap(tester, 'Crear espacio');
          expect(find.byType(BackupsScreen), findsNothing);
          expect(find.byType(ImportBackupScreen), findsNothing);
          expect(
            find.text('Respaldo importado. Ya puedes usar su espacio.'),
            findsOneWidget,
          );
          expect(
            tester.widget<HomeScreen>(find.byType(HomeScreen)).workspace.id,
            'restored',
          );
        }
        await tester.pumpWidget(const SizedBox());
        session.dispose();
        theme.dispose();
        await auth.events.close();
      },
    );
  }

  testWidgets('a backup already brought opens its space, without a new one', (
    tester,
  ) async {
    final auth = FakeAuth('user');
    final session = SessionController(auth),
        theme = ThemeController(persist: false);
    final backups = Backups()..contents = {'existingWorkspaceId': 'restored'};
    await tester.pumpWidget(
      MoneyManagerApp(
        session: session,
        theme: theme,
        repository: RestoredFinance(backups),
        backups: backups,
        backupFiles: Files(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(PistoNavBar),
        matching: find.byTooltip('Más'),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Respaldos');
    await bring(tester);
    expect(find.text('Este respaldo ya lo trajiste'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Crear espacio'), findsNothing);
    await tap(tester, 'Abrir «Casa»');
    expect(backups.confirms, 0);
    expect(
      tester.widget<HomeScreen>(find.byType(HomeScreen)).workspace.id,
      'restored',
    );
    // Lo dijo la baraja del cambio de espacio: abajo no queda ningún aviso.
    expect(find.byType(SnackBar), findsNothing);
    await tester.pumpWidget(const SizedBox());
    session.dispose();
    theme.dispose();
    await auth.events.close();
  });

  group('the server contract', () {
    late List<http.Request> requests;
    late DateTime now;
    late int open;
    late ApiBackupRepository repo;
    http.Response json(Object body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
    setUp(() {
      requests = [];
      now = DateTime(2026, 12, 28, 9);
      open = 0;
      repo = ApiBackupRepository(
        ApiClient(
          baseUrl: 'http://localhost/api/v1',
          auth: FakeAuth('user'),
          transport: MockClient((request) async {
            requests.add(request);
            expect(request.headers['Authorization'], 'Bearer synthetic-token');
            if (request.url.path.endsWith('/preview')) {
              // Como el servidor: dos abiertas por persona, y no más.
              if (open == 2) {
                return json({
                  'message':
                      'Tienes dos vistas previas abiertas. Espera a que '
                      'caduquen (hasta 15 minutos).',
                }, 400);
              }
              open++;
              return json({...previewData(), 'previewId': 'p$open'});
            }
            if (request.url.path.endsWith('/confirm')) {
              return json({'workspaceId': 'restored'});
            }
            return json({'format': 'pisto', 'version': 1});
          }),
        ),
        now: () => now,
      );
    });

    test('uses auth, UTC for native files and explicit confirmation', () async {
      final file = BackupFile('a.pisto.json', Uint8List.fromList([123, 125]));
      await repo.preview('space', file, '-06:00');
      expect(jsonDecode(requests.first.body)['dateOffset'], '+00:00');
      expect(jsonDecode(requests.first.body)['backupBase64'], 'e30=');
      expect(await repo.confirm('space', 'p1', 'Personal'), 'restored');
      expect(jsonDecode(requests[1].body)['confirm'], true);
      expect(utf8.decode(await repo.export('space')), contains('pisto'));
      expect(requests.last.method, 'GET');
      await expectLater(
        repo.preview(
          'space',
          BackupFile('large.mmbackup', Uint8List(maxBackupBytes + 1)),
          '-06:00',
        ),
        throwsA(isA<ApiException>()),
      );
      expect(requests.length, 3);
    });

    test('looking at the same file again does not spend another review', () async {
      BackupFile file(int id) =>
          BackupFile('a.mmbackup', Uint8List.fromList([id]));
      final honduras = await repo.preview('space', file(1), '-06:00');
      await repo.preview('space', file(1), '+00:00');
      // Volver a la hora de antes: la que ya se tenía.
      expect((await repo.preview('space', file(1), '-06:00')).id, honduras.id);
      expect(requests, hasLength(2));
      // Otro archivo sí choca con el límite, y se dice desde qué hora se puede.
      now = now.add(const Duration(minutes: 3));
      await expectLater(
        repo.preview('space', file(2), '-06:00'),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            allOf(contains('9:16'), isNot(contains('caduquen'))),
          ),
        ),
      );
      // Pasado su tiempo ya no se reutiliza: el servidor la olvidó.
      now = now.add(const Duration(minutes: 13));
      open = 0;
      await repo.preview('space', file(1), '-06:00');
      expect(requests, hasLength(4));
    });

    test('once its space is created the old review is not reused', () async {
      final file = BackupFile('a.pisto.json', Uint8List.fromList([1]));
      final first = await repo.preview('space', file, '-06:00');
      await repo.confirm('space', first.id, 'Casa');
      await repo.preview('space', file, '-06:00');
      expect(
        requests.where((r) => r.url.path.endsWith('/preview')),
        hasLength(2),
      );
    });
  });

  group('bringing a backup', () {
    testWidgets('the file is read on choosing it and confirmed once', (
      tester,
    ) async {
      Object? closed;
      final backups = Backups()..contents = twoAccounts();
      await open(tester, backups, Files(), onClosed: (r) => closed = r);
      await bring(tester);
      expect(backups.previews, 1);
      expect(backups.confirms, 0);
      expect(
        find.text('2\u00A0cuentas · 1\u00A0categoría · 2\u00A0movimientos'),
        findsOne,
      );
      expect(find.text('L 18,450.00'), findsOneWidget);
      expect(find.text('Archivada'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      await tap(tester, 'Crear espacio');
      expect(find.byType(AlertDialog), findsNothing);
      expect(backups.confirms, 1);
      expect(
        closed,
        isA<ImportedBackup>()
            .having((r) => r.workspace, 'workspace', 'restored')
            .having((r) => r.existed, 'existed', isFalse),
      );
    });

    testWidgets('the button and what went wrong are always in view', (
      tester,
    ) async {
      final backups = Backups()
        ..contents = twoAccounts(accounts: 9)
        ..failures.add(const ApiException('No se pudo.', status: 409));
      await open(tester, backups, Files(), size: const Size(360, 640));
      await bring(tester);
      final button = find.widgetWithText(FilledButton, 'Crear espacio');
      // Nueve cuentas: se ven las primeras y se piden las demás.
      expect(find.text('Cuenta 8'), findsNothing);
      await tap(tester, 'Ver las 9 cuentas');
      expect(find.text('Cuenta 8'), findsOneWidget);
      expect(button.hitTestable(), findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      final error = find.text('No se pudo.');
      final screen = Offset.zero & const Size(360, 640);
      expect(screen.contains(tester.getCenter(error)), isTrue);
      expect(
        tester.getBottomLeft(error).dy,
        lessThanOrEqualTo(tester.getTopLeft(button).dy),
      );
      // No llegó a crearse: el nombre se puede corregir.
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
    });

    testWidgets('the progress is in view while it works', (tester) async {
      final backups = Backups()
        ..contents = twoAccounts(accounts: 9)
        ..confirming = Completer<String>();
      await open(tester, backups, Files(), size: const Size(360, 640));
      await bring(tester);
      await tester.tap(find.text('Crear espacio'));
      await tester.pump();
      final bar = tester.getRect(find.byType(LinearProgressIndicator));
      expect(bar.top, greaterThan(0));
      expect(bar.bottom, lessThan(640));
      // «Atrás» explica por qué no sale.
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(ImportBackupScreen), findsOneWidget);
      expect(
        find.text('Se está creando tu espacio. Espera un momento.'),
        findsOneWidget,
      );
      backups.confirming!.complete('restored');
      await tester.pumpAndSettle();
      expect(find.byType(ImportBackupScreen), findsNothing);
    });

    testWidgets('the clock of the phone does not decide if it expired', (
      tester,
    ) async {
      // Una hora adelantado: para el servidor, la revisión acaba de empezar.
      DateTime ahead() => DateTime.now().add(const Duration(hours: 1));
      final backups = Backups()..clock = ahead;
      await open(tester, backups, Files(), clock: ahead);
      await bring(tester);
      await tap(tester, 'Crear espacio');
      expect(backups.previews, 1);
      expect(backups.confirms, 1);
      expect(find.byType(ImportBackupScreen), findsNothing);
    });

    testWidgets('a review that expired is made again by itself', (
      tester,
    ) async {
      var now = DateTime(2026, 12, 28, 9);
      final backups = Backups()..clock = () => now;
      await open(tester, backups, Files(), clock: () => now);
      await bring(tester);
      now = now.add(const Duration(minutes: 20));
      await tap(tester, 'Crear espacio');
      expect(backups.previews, 2);
      expect(backups.confirmed, ['preview-2']);
      expect(find.byType(ImportBackupScreen), findsNothing);
    });

    testWidgets('also when it is the server who forgot it', (tester) async {
      final backups = Backups()..failures.add(gone);
      await open(tester, backups, Files());
      await bring(tester);
      await tap(tester, 'Crear espacio');
      expect(backups.confirmed, ['preview-1', 'preview-2']);
      expect(find.byType(ImportBackupScreen), findsNothing);
      // Si la nueva tampoco vale, se dice; no se queda dando vueltas.
      final again = Backups()..failures.addAll([gone, gone, gone]);
      await open(tester, again, Files());
      await bring(tester);
      await tap(tester, 'Crear espacio');
      expect(again.confirms, 2);
      expect(find.textContaining('caducada'), findsOneWidget);
    });

    testWidgets('without an answer it can be repeated and nothing doubles', (
      tester,
    ) async {
      Object? closed;
      final backups = Backups()..failures.addAll([noAnswer, gone]);
      await open(tester, backups, Files(), onClosed: (r) => closed = r);
      await bring(tester);
      await tap(tester, 'Crear espacio');
      expect(find.textContaining('No llegó la respuesta'), findsOneWidget);
      // El espacio podría existir con ese nombre.
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      // Al volver a mirar, resulta que sí se había creado.
      backups.contents = {'existingWorkspaceId': 'made'};
      await tap(tester, 'Intentar otra vez');
      expect(backups.confirms, 2);
      expect(
        closed,
        isA<ImportedBackup>()
            .having((r) => r.workspace, 'workspace', 'made')
            .having((r) => r.existed, 'existed', isFalse),
      );
    });

    testWidgets('the name is the one the space had, never repeated', (
      tester,
    ) async {
      Future<String> suggested(String file, List<String> mine) async {
        final files = Files()
          ..file = BackupFile('a.pisto.json', pistoBackup(name: file));
        await open(
          tester,
          Backups(),
          files,
          spaces: [
            for (final (i, name) in mine.indexed)
              Workspace(id: '$i', name: name, currency: 'HNL', role: 'owner'),
          ],
        );
        await bring(tester);
        return nameField(tester);
      }

      expect(await suggested('Casa', ['Personal']), 'Casa');
      expect(await suggested('Casa', ['casa']), 'Casa (respaldo)');
      expect(
        await suggested('Casa', ['Casa', 'Casa (respaldo)']),
        'Casa (respaldo 2)',
      );
      final long = 'n' * 100;
      final fitted = await suggested(long, [long]);
      expect(fitted, hasLength(100));
      expect(fitted, endsWith(' (respaldo)'));
      // Uno de Money Manager no trae nombre.
      final files = Files()
        ..file = BackupFile('mis.mmbackup', Uint8List.fromList([1]));
      await open(tester, Backups(), files);
      await bring(tester);
      expect(nameField(tester), 'Money Manager');
    });

    testWidgets('a name is required', (tester) async {
      final backups = Backups();
      await open(tester, backups, Files());
      await bring(tester);
      await tester.enterText(find.byType(TextField), '   ');
      await tap(tester, 'Crear espacio');
      expect(backups.confirms, 0);
      expect(find.text('Escribe un nombre de 1 a 100 caracteres.'), findsOne);
    });

    testWidgets('changing the hour of the dates reads the file again', (
      tester,
    ) async {
      final backups = Backups()
        ..contents = {
          ...twoAccounts(),
          'warnings': ['Las transferencias se leen distinto.'],
        };
      final files = Files()
        ..file = BackupFile('mis.mmbackup', Uint8List.fromList([1]));
      await open(tester, backups, files);
      await bring(tester);
      expect(backups.offsets, ['-06:00']);
      // Los avisos de otra app van a la vista.
      expect(find.text('Las transferencias se leen distinto.'), findsOneWidget);
      await tap(tester, 'UTC');
      expect(backups.offsets, ['-06:00', '+00:00']);
      expect(find.text('Crear espacio'), findsOneWidget);
    });

    testWidgets('a cancelled or wrong file never reaches the server', (
      tester,
    ) async {
      final backups = Backups();
      final files = Files()..file = null;
      await open(tester, backups, files);
      await bring(tester);
      expect(backups.previews, 0);
      expect(find.text('Elegir archivo'), findsOneWidget);
      files.file = BackupFile('foto.jpg', Uint8List.fromList([1]));
      await tap(tester, 'Elegir archivo');
      expect(backups.previews, 0);
      expect(find.textContaining('.mmbackup de hasta 8 MB'), findsOneWidget);
    });

    testWidgets('a file that cannot be read can be tried again or changed', (
      tester,
    ) async {
      final backups = Backups()..previewFails = noAnswer;
      await open(tester, backups, Files());
      await bring(tester);
      expect(find.text('No pudimos conectar.'), findsOneWidget);
      expect(find.text('Cambiar'), findsOneWidget);
      backups.previewFails = null;
      await tap(tester, 'Analizar otra vez');
      expect(backups.previews, 2);
      expect(find.text('Crear espacio'), findsOneWidget);
    });

    testWidgets('hidden amounts can be shown here to check them', (
      tester,
    ) async {
      final backups = Backups()..contents = twoAccounts();
      final privacy = PrivacyController()
        ..setHideTotals(true)
        ..setHideAmounts(true);
      addTearDown(privacy.dispose);
      await open(tester, backups, Files(), privacy: privacy);
      await bring(tester);
      await tap(tester, 'Ejemplos de movimientos');
      expect(find.textContaining('18,450'), findsNothing);
      expect(find.textContaining('450.00'), findsNothing);
      expect(find.text('••••'), findsNWidgets(4));
      expect(find.text('Importes ocultos'), findsOneWidget);
      await tap(tester, 'Mostrar');
      expect(find.text('L 18,450.00'), findsOneWidget);
      expect(find.text('L 450.00'), findsOneWidget);
      // Solo aquí: la preferencia no cambia.
      expect(privacy.hideTotals, isTrue);
    });

    testWidgets('a movement without a note leaves no empty line', (
      tester,
    ) async {
      final backups = Backups()..contents = twoAccounts();
      await open(tester, backups, Files());
      await bring(tester);
      await tap(tester, 'Ejemplos de movimientos');
      final details = [
        for (final text in tester.widgetList<Text>(find.textContaining('BAC')))
          text.data!,
      ].where((text) => text.contains('\n')).toList();
      expect(details, hasLength(2));
      expect(details.first, endsWith('Súper'));
      for (final text in details) {
        expect(text.split('\n').every((line) => line.isNotEmpty), isTrue);
        // La fecha se lee, no llega como la manda el servidor.
        expect(text, isNot(contains('T18:00')));
      }
    });
  });

  group('taking the data out', () {
    testWidgets('a cancelled save is not reported as done', (tester) async {
      final backups = Backups(), files = Files();
      await open(tester, backups, files);
      expect(backups.exports, 0);
      await tap(tester, 'Guardar respaldo');
      expect(backups.exports, 1);
      expect(files.saves, 1);
      expect(find.textContaining('No se guardó'), findsOneWidget);
      files.saved = true;
      await tap(tester, 'Guardar respaldo');
      expect(
        find.text('Respaldo guardado. Consérvalo en un lugar privado.'),
        findsOneWidget,
      );
    });

    testWidgets("the file is named after this phone's day and hour", (
      tester,
    ) async {
      // Las 11:50 de la noche ya son el día siguiente en UTC.
      final late = DateTime(2026, 12, 28, 23, 50);
      final files = Files()..saved = true;
      await open(tester, Backups(), files, clock: () => late);
      await tap(tester, 'Guardar respaldo');
      await tap(tester, 'Exportar a Excel');
      expect(files.names, [
        'pisto-2026-12-28-2350.pisto.json',
        'pisto-movimientos-2026-12-28-2350.csv',
      ]);
    });

    testWidgets('the last backup is remembered only when a file was saved', (
      tester,
    ) async {
      final usage = MemoryUsageStore(), files = Files();
      final now = DateTime(2026, 12, 28, 10);
      await open(tester, Backups(), files, usage: usage, clock: () => now);
      expect(find.text('Aún no has guardado ninguno'), findsOneWidget);
      await tap(tester, 'Guardar respaldo');
      expect(await usage.lastBackup('space'), isNull, reason: 'se canceló');
      files.saved = true;
      // La hoja de Excel no es un respaldo.
      await tap(tester, 'Exportar a Excel');
      expect(await usage.lastBackup('space'), isNull);
      await tap(tester, 'Guardar respaldo');
      expect(await usage.lastBackup('space'), now);
      expect(find.text('Tu último respaldo: hoy'), findsOneWidget);
      expect(await usage.lastBackup('other'), isNull);
    });

    testWidgets('Atrás while it prepares explains it and lets you leave', (
      tester,
    ) async {
      final backups = Backups()..exporting = Completer<Uint8List>();
      final files = Files()..saved = true;
      await open(tester, backups, files);
      await tester.tap(find.text('Guardar respaldo'));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(BackupsScreen), findsOneWidget);
      expect(find.text('Se está preparando el archivo.'), findsOneWidget);
      await tester.tap(find.text('Salir sin guardar'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(BackupsScreen), findsNothing);
      // Lo que llegue después ya no abre nada.
      backups.exporting!.complete(pistoBackup());
      await tester.pumpAndSettle();
      expect(files.saves, 0);
    });

    testWidgets('an old backup is noticed, a recent one is not', (
      tester,
    ) async {
      final now = DateTime(2026, 12, 28, 10);
      for (final (days, old) in [(30, false), (31, true)]) {
        final usage = MemoryUsageStore();
        await usage.saveLastBackup('space', now.subtract(Duration(days: days)));
        await open(tester, Backups(), Files(), usage: usage, clock: () => now);
        expect(
          find.byIcon(LucideIcons.clockAlert),
          old ? findsOneWidget : findsNothing,
          reason: '$days días',
        );
      }
    });
  });

  test('the last backup is told in calendar days', () {
    final now = DateTime(2026, 12, 28, 1);
    String at(DateTime? date) => lastBackupText(date, now);
    expect(at(null), 'Aún ninguno');
    expect(at(DateTime(2026, 12, 28)), 'Hoy');
    // Dos horas antes, pero ayer.
    expect(at(DateTime(2026, 12, 27, 23)), 'Ayer');
    expect(at(DateTime(2026, 12, 16, 22)), 'Hace 12 días');
    expect(at(DateTime(2026, 9, 1)), 'Hace 3 meses');
    expect(at(DateTime(2024, 9, 1)), 'Hace más de un año');
    // Quien nunca guardó ninguno no recibe avisos.
    expect(backupIsOld(null, now), isFalse);
  });

  group('the spreadsheet', () {
    Map<String, dynamic> movement(
      String id,
      String kind,
      List<(String, int)> entries, {
      String at = '2026-10-09T18:05:00.000Z',
      String? note,
      String? category,
      bool cancelled = false,
    }) => {
      'id': id,
      'kind': kind,
      'categoryId': category,
      'occurredAt': at,
      'deletedAt': cancelled ? at : null,
      'note': note,
      'entries': [
        for (final (account, minor) in entries)
          {'accountId': account, 'currency': 'HNL', 'amountMinor': '$minor'},
      ],
    };
    List<String> rows(List<Map<String, dynamic>> movements) {
      final text = utf8.decode(
        movementsSheet(pistoBackup(movements: movements)),
        allowMalformed: false,
      );
      final lines = text.split('\r\n');
      expect(lines.removeLast(), isEmpty, reason: 'termina con salto de línea');
      return lines.skip(1).toList();
    }

    String when(String iso) {
      final at = DateTime.parse(iso).toLocal();
      String two(int n) => '$n'.padLeft(2, '0');
      return '${at.year}-${two(at.month)}-${two(at.day)},'
          '${two(at.hour)}:${two(at.minute)}';
    }

    test('opens with accents in Excel and names its columns', () {
      final bytes = movementsSheet(pistoBackup());
      expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
      expect(
        utf8.decode(bytes),
        contains(
          'Fecha,Hora,Tipo,Cuenta,Categoría,Importe,Moneda,Otra cuenta,Nota\r\n',
        ),
      );
    });

    test('one row per account, in order, without the cancelled ones', () {
      const early = '2026-10-08T18:05:00.000Z',
          late = '2026-10-09T18:05:00.000Z';
      expect(
        rows([
          movement('3', 'transfer', [('bank', 50000), ('cash', -50000)]),
          movement('2', 'expense', [('cash', -125005)], category: 'food'),
          movement('9', 'expense', [('cash', -100)], cancelled: true),
          movement('1', 'opening_balance', [('cash', 200000)], at: early),
        ]),
        [
          '${when(early)},Saldo inicial,Efectivo,,2000.00,HNL,,',
          '${when(late)},Gasto,Efectivo,Comida,-1250.05,HNL,,',
          '${when(late)},Transferencia,Efectivo,,-500.00,HNL,"BAC, ahorro",',
          '${when(late)},Transferencia,"BAC, ahorro",,500.00,HNL,Efectivo,',
        ],
      );
    });

    test('a note is never a formula nor breaks the row', () {
      String note(String text) => rows([
        movement('1', 'income', [('cash', 5)], note: text),
      ]).single;
      expect(note('=1+1'), endsWith(",'=1+1"));
      expect(note('@x'), endsWith(",'@x"));
      expect(note('Dijo "sí", y ya'), endsWith(',"Dijo ""sí"", y ya"'));
      expect(note('dos\nlíneas'), endsWith(',"dos\nlíneas"'));
      expect(note('café'), contains(',0.05,HNL,,café'));
    });
  });

  group('large text', () {
    setUpAll(loadFonts);
    testWidgets('nothing overflows on a narrow phone at 200 %', (tester) async {
      final backups = Backups()
        ..contents = {
          ...twoAccounts(accounts: 7),
          'warnings': ['Un aviso.'],
        };
      final files = Files()
        ..file = BackupFile(
          'mis-gastos-de-la-casa-2026.mmbackup',
          Uint8List.fromList([1]),
        );
      await open(tester, backups, files, size: const Size(320, 640), scale: 2);
      expect(tester.takeException(), isNull);
      await bring(tester);
      await tap(tester, 'Ejemplos de movimientos');
      await tap(tester, 'Categorías');
      expect(tester.takeException(), isNull);
      // Las cifras se leen enteras.
      final amount = tester.renderObject<RenderParagraph>(
        find.text('L 18,450.00'),
      );
      expect(amount.didExceedMaxLines, isFalse);
    });
  });
}

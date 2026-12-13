import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/features/backups/backup_files.dart';
import 'package:money_manager/features/backups/backup_repository.dart';
import 'package:money_manager/features/backups/export_backup_screen.dart';
import 'package:money_manager/features/backups/import_backup_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:money_manager/features/home/home_screen.dart';

import 'widget_test.dart' show FakeAuth, FakeFinance;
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

class Files implements BackupFiles {
  BackupFile? file = BackupFile(
    'synthetic.pisto.json',
    Uint8List.fromList([123, 125]),
  );
  bool saved = false;
  int saves = 0;
  @override
  Future<BackupFile?> pick() async => file;
  @override
  Future<bool> save(String name, Uint8List bytes) async {
    expect(name.endsWith('.pisto.json'), true);
    saves++;
    return saved;
  }
}

class Backups implements BackupRepository {
  int previews = 0, confirms = 0, exports = 0;
  bool expired = false, fail = false;
  @override
  Future<BackupPreview> preview(
    String workspace,
    BackupFile file,
    String offset,
  ) async {
    previews++;
    final data = previewData();
    if (expired) {
      data['expiresAt'] = DateTime.now()
          .subtract(const Duration(minutes: 1))
          .toUtc()
          .toIso8601String();
    }
    return BackupPreview(data);
  }

  @override
  Future<String> confirm(String workspace, String preview, String name) async {
    confirms++;
    if (fail) throw const ApiException('Intenta nuevamente.');
    return 'restored';
  }

  @override
  Future<Uint8List> export(String workspace) async {
    exports++;
    return Uint8List.fromList([123, 125]);
  }
}

class RestoredFinance extends FakeFinance {
  RestoredFinance(this.backups);
  final Backups backups;
  @override
  Future<List<Workspace>> workspaces() async => [
    space,
    if (backups.confirms > 0)
      const Workspace(
        id: 'restored',
        name: 'Respaldo personal',
        currency: 'HNL',
        role: 'owner',
      ),
  ];
}

Future<void> tap(WidgetTester tester, String label) async {
  final finder = find.text(label);
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  // Centrado, no solo «visible»: pegado al borde podría quedar bajo la barra
  // inferior.
  await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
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
        // Exportar e importar comparten la ficha Respaldos, tras Cuentas y
        // Categorías. Quien solo ve el espacio solo puede exportar: la ficha abre
        // la exportación sin hoja de por medio.
        expect(find.text('Respaldos'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Cuentas')).dy,
          lessThan(tester.getTopLeft(find.text('Respaldos')).dy),
        );
        if (viewer) {
          expect(find.text('Exportar respaldo'), findsOneWidget);
          await tap(tester, 'Respaldos');
          expect(find.byType(BottomSheet), findsNothing);
          expect(find.byType(ExportBackupScreen), findsOneWidget);
        } else {
          expect(find.text('Exportar o importar'), findsOneWidget);
          await tap(tester, 'Respaldos');
          expect(find.text('Exportar respaldo'), findsOneWidget);
          expect(find.text('Importar respaldo'), findsOneWidget);
          await tester.tap(find.text('Importar respaldo'));
          await tester.pumpAndSettle();
          await tap(tester, 'Seleccionar archivo');
          await tap(tester, 'Analizar sin importar');
          await tap(tester, 'Revisé los saldos y las advertencias');
          await tap(tester, 'Confirmar importación');
          await tap(tester, 'Importar');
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
  test('HTTP backup contract uses auth, UTC for native files and explicit confirmation', () async {
    final requests = <http.Request>[];
    final repo = ApiBackupRepository(
      ApiClient(
        baseUrl: 'http://localhost/api/v1',
        auth: FakeAuth('user'),
        transport: MockClient((request) async {
          requests.add(request);
          expect(request.headers['Authorization'], 'Bearer synthetic-token');
          return http.Response(
            jsonEncode(
              request.url.path.endsWith('/preview')
                  ? previewData()
                  : request.url.path.endsWith('/confirm')
                  ? {'workspaceId': 'restored'}
                  : {'format': 'pisto', 'version': 1},
            ),
            200,
          );
        }),
      ),
    );
    await repo.preview('space', Files().file!, '-06:00');
    expect(jsonDecode(requests.first.body)['dateOffset'], '+00:00');
    expect(jsonDecode(requests.first.body)['backupBase64'], 'e30=');
    expect(await repo.confirm('space', 'preview', 'Personal'), 'restored');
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
  testWidgets(
    'preview makes no writes; checkbox and confirmation required; failed writes retry manually',
    (tester) async {
      final backups = Backups()..fail = true;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ImportBackupScreen(
              workspace: space,
              repository: backups,
              files: Files(),
            ),
          ),
        ),
      );
      await tap(tester, 'Seleccionar archivo');
      await tap(tester, 'Analizar sin importar');
      expect(backups.previews, 1);
      expect(backups.confirms, 0);
      await tester.scrollUntilVisible(
        find.text('Confirmar importación'),
        250,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirmar importación'),
      );
      expect(button.onPressed, isNull);
      await tap(tester, 'Revisé los saldos y las advertencias');
      await tap(tester, 'Confirmar importación');
      expect(backups.confirms, 0);
      await tap(tester, 'Cancelar');
      expect(backups.confirms, 0);
      await tap(tester, 'Confirmar importación');
      await tap(tester, 'Importar');
      expect(backups.confirms, 1);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, false);
      await tester.pump(const Duration(seconds: 2));
      expect(backups.confirms, 1);
      await tap(tester, 'Reintentar confirmación');
      await tap(tester, 'Importar');
      expect(backups.confirms, 2);
    },
  );
  testWidgets(
    'expired previews cannot be confirmed and cancelled picker does not analyze',
    (tester) async {
      final backups = Backups()..expired = true;
      final files = Files()..file = null;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ImportBackupScreen(
              workspace: space,
              repository: backups,
              files: files,
            ),
          ),
        ),
      );
      await tap(tester, 'Seleccionar archivo');
      expect(backups.previews, 0);
      files.file = Files().file;
      await tap(tester, 'Seleccionar archivo');
      await tap(tester, 'Analizar sin importar');
      await tap(tester, 'Revisé los saldos y las advertencias');
      await tap(tester, 'Confirmar importación');
      expect(backups.confirms, 0);
      expect(find.textContaining('caducó'), findsOneWidget);
    },
  );
  testWidgets(
    'export only runs on request and cancelled save is not reported as success',
    (tester) async {
      final backups = Backups(), files = Files();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ExportBackupScreen(
              workspace: space,
              repository: backups,
              files: files,
            ),
          ),
        ),
      );
      expect(backups.exports, 0);
      await tap(tester, 'Exportar y guardar archivo');
      expect(backups.exports, 1);
      expect(files.saves, 1);
      expect(
        find.text('Exportación cancelada. No se guardó el archivo.'),
        findsOneWidget,
      );
      files.saved = true;
      await tap(tester, 'Exportar y guardar archivo');
      expect(
        find.text('Respaldo guardado. Consérvalo en un lugar privado.'),
        findsOneWidget,
      );
    },
  );
}

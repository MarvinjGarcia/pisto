import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/features/settings/settings_repository.dart';
import 'package:money_manager/features/settings/settings_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'widget_test.dart' show FakeAuth;

extension SettingsScroll on WidgetTester {
  Future<void> scrollSettingsUntilVisible(Finder finder, double delta) =>
      scrollUntilVisible(
        finder,
        delta,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
}

class FakeSettings implements SettingsRepository {
  int profiles = 0, spaces = 0;
  bool fail = false;
  Completer<ProfileSettings>? pending;
  List<String>? profileValues;
  @override
  Future<ProfileSettings> profile() async => pending == null
      ? const ProfileSettings('Marvin', 'UTC')
      : pending!.future;
  @override
  Future<void> saveProfile(String name, String timezone) async {
    if (fail) throw Exception('private error');
    profiles++;
    profileValues = [name, timezone];
  }

  @override
  Future<WorkspaceSettings> saveWorkspace(
    String id,
    String name,
    String currency,
  ) async {
    spaces++;
    return WorkspaceSettings(name, currency);
  }
}

void main() {
  test(
    'settings HTTP contract only sends editable profile/workspace fields',
    () async {
      final auth = FakeAuth('user');
      final requests = <http.Request>[];
      final api = ApiClient(
        baseUrl: 'http://localhost/api/v1',
        auth: auth,
        transport: MockClient((request) async {
          requests.add(request);
          expect(request.headers['Authorization'], 'Bearer synthetic-token');
          return http.Response(
            jsonEncode(
              request.method == 'GET'
                  ? {
                      'profile': {'display_name': 'Marvin', 'timezone': 'UTC'},
                    }
                  : {'name': 'Personal', 'base_currency': 'USD'},
            ),
            200,
          );
        }),
      );
      final repository = ApiSettingsRepository(api);
      expect((await repository.profile()).timezone, 'UTC');
      await repository.saveProfile('Marvin', 'America/Tegucigalpa');
      final space = await repository.saveWorkspace('one', 'Personal', 'USD');
      expect(space.currency, 'USD');
      expect(requests[1].method, 'PATCH');
      expect(requests[1].url.path, '/api/v1/me/settings');
      expect(jsonDecode(requests[1].body), {
        'displayName': 'Marvin',
        'timezone': 'America/Tegucigalpa',
      });
      expect(requests[2].url.path, '/api/v1/workspaces/one/settings');
      expect(jsonDecode(requests[2].body), {
        'name': 'Personal',
        'baseCurrency': 'USD',
      });
      api.dispose();
      await auth.events.close();
    },
  );
  ThemeController? theme;
  var spacesOpened = 0;
  Future<void> render(
    WidgetTester tester,
    FakeSettings repository, {
    String role = 'owner',
    String key = 'one',
    bool canManage = true,
  }) async {
    theme = ThemeController(persist: false);
    spacesOpened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsScreen(
            key: ValueKey(key),
            workspace: Workspace(
              id: key,
              name: 'Personal',
              currency: 'HNL',
              role: role,
            ),
            repository: repository,
            theme: theme!,
            onManageSpaces: canManage
                ? () async {
                    spacesOpened++;
                    return Workspace(
                      id: key,
                      name: 'Viaje',
                      currency: 'USD',
                      role: role,
                    );
                  }
                : null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  tearDown(() {
    theme?.dispose();
    theme = null;
  });
  testWidgets(
    'profile validation and a searched timezone save independently of role',
    (tester) async {
      final repository = FakeSettings();
      await render(tester, repository, role: 'viewer');
      await tester.enterText(find.byType(TextFormField).first, '');
      await tester.scrollSettingsUntilVisible(find.text('Guardar perfil'), 200);
      await tester.tap(find.text('Guardar perfil'));
      await tester.pumpAndSettle();
      expect(repository.profiles, 0);
      expect(find.text('Este campo es obligatorio.'), findsOneWidget);
      await tester.scrollSettingsUntilVisible(
        find.byType(TextFormField).first,
        -200,
      );
      await tester.enterText(find.byType(TextFormField).first, ' Ana ');
      // La zona se elige de una lista con buscador, por ciudad o por país.
      await tester.tap(find.textContaining('Tiempo universal'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'hondu');
      await tester.pumpAndSettle();
      expect(find.text('Madrid'), findsNothing);
      await tester.tap(find.text('Tegucigalpa'));
      await tester.pumpAndSettle();
      await tester.scrollSettingsUntilVisible(find.text('Guardar perfil'), 200);
      await tester.tap(find.text('Guardar perfil'));
      await tester.pumpAndSettle();
      expect(repository.profileValues, ['Ana', 'America/Tegucigalpa']);
      expect(find.text('Guardar espacio'), findsNothing);
    },
  );
  testWidgets(
    'the space is not edited here: one tap opens Espacios and shows the result',
    (tester) async {
      final repository = FakeSettings();
      await render(tester, repository);
      // Ni nombre ni moneda del espacio en Configuración: solo la fila.
      expect(find.text('Guardar espacio'), findsNothing);
      expect(find.text('Nombre del espacio'), findsNothing);
      await tester.scrollSettingsUntilVisible(find.text('Gestionar'), 200);
      expect(find.text('Personal'), findsOneWidget);
      await tester.tap(find.text('Gestionar'));
      await tester.pumpAndSettle();
      expect(spacesOpened, 1);
      // Al volver se ve cómo quedó el espacio.
      expect(find.text('Viaje'), findsOneWidget);
      expect(find.textContaining('USD · Dólar estadounidense'), findsOneWidget);
      expect(repository.spaces, 0);
    },
  );
  testWidgets(
    'the save buttons are as wide as their text, not full-width bars',
    (tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await render(tester, FakeSettings());
      for (final label in ['Guardar perfil']) {
        final button = find.widgetWithText(FilledButton, label);
        expect(button, findsOneWidget, reason: label);
        // La pantalla mide 390 con 20 de margen: una barra mediría 350 (el texto de
        // pruebas es más ancho que Gabarito, de ahí un margen holgado).
        expect(tester.getSize(button).width, lessThan(300), reason: label);
        // Pegado a la derecha, bajo los campos.
        expect(tester.getTopRight(button).dx, closeTo(370, 1), reason: label);
      }
    },
  );

  testWidgets('Configuración is split into titled sections with an icon', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await render(tester, FakeSettings());
    for (final title in [
      'Mi perfil',
      'Espacio actual',
      'Apariencia',
      'Mascota',
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    // Perfil | espacio | apariencia | mascota: una línea entre cada par.
    // Seguridad y privacidad añaden la suya solo si se muestran (aquí no).
    expect(find.byType(Divider), findsNWidgets(3));
    final theme = Theme.of(tester.element(find.text('Mi perfil')));
    expect(
      tester.widget<Text>(find.text('Mi perfil')).style?.fontSize,
      theme.textTheme.titleMedium?.fontSize,
    );
  });

  testWidgets('without access to Espacios the space is only shown', (
    tester,
  ) async {
    await render(tester, FakeSettings(), role: 'member', canManage: false);
    await tester.scrollSettingsUntilVisible(find.text('Espacio actual'), 200);
    expect(find.text('Gestionar'), findsNothing);
    expect(find.textContaining('Miembro'), findsOneWidget);
  });
  testWidgets('private errors are sanitized and profile save may be retried', (
    tester,
  ) async {
    final repository = FakeSettings()..fail = true;
    await render(tester, repository);
    await tester.scrollSettingsUntilVisible(find.text('Guardar perfil'), 200);
    await tester.tap(find.text('Guardar perfil'));
    await tester.pumpAndSettle();
    expect(find.text('private error'), findsNothing);
    await tester.scrollSettingsUntilVisible(
      find.text('No pudimos cargar o guardar la configuración.'),
      -200,
    );
    expect(
      find.text('No pudimos cargar o guardar la configuración.'),
      findsOneWidget,
    );
    repository.fail = false;
    await tester.scrollSettingsUntilVisible(find.text('Guardar perfil'), 200);
    await tester.tap(find.text('Guardar perfil'));
    await tester.pumpAndSettle();
    expect(repository.profiles, 1);
  });
}

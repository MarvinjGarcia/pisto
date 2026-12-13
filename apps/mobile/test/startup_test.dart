import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/brand/pisto_loading.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:money_manager/features/workspaces/workspace_shell.dart';

import 'widget_test.dart' show FakeAuth, FakeFinance;

class PendingWorkspaces extends FakeFinance {
  final result = Completer<List<Workspace>>();
  @override
  Future<List<Workspace>> workspaces() => result.future;
}

void main() {
  setUpAll(() async {
    final fonts = FontLoader('Gabarito');
    fonts.addFont(rootBundle.load('assets/fonts/Gabarito-Regular.ttf'));
    await fonts.load();
  });
  for (final brightness in Brightness.values) {
    testWidgets(
      'brand loading fits small screens and large text ($brightness)',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: pistoTheme(brightness),
            home: const Scaffold(body: PistoLoadingView(slow: true)),
          ),
        );
        await tester.pump(const Duration(milliseconds: 1200));
        if (const bool.fromEnvironment('PISTO_STARTUP_PREVIEW')) {
          await expectLater(
            find.byType(Scaffold),
            matchesGoldenFile(
              '../../../output/previews/startup-${brightness.name}.png',
            ),
          );
        }
        await tester.pumpWidget(
          MaterialApp(
            theme: pistoTheme(brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(2),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: const Scaffold(body: PistoLoadingView(slow: true)),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Tu dinero, más claro'), findsOneWidget);
        expect(find.text('Despertando el servidor…'), findsOneWidget);
        // Un solo indicador de carga: el punto de la i, no una barra aparte.
        expect(find.byType(LinearProgressIndicator), findsNothing);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'real data ends the intro immediately; slow notice does not trigger more requests',
    (tester) async {
      final finance = PendingWorkspaces();
      final auth = FakeAuth('user');
      final theme = ThemeController(persist: false);
      await tester.pumpWidget(
        MaterialApp(
          home: WorkspaceShell(repository: finance, auth: auth, theme: theme),
        ),
      );
      expect(find.byType(PistoLoadingView), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Despertando el servidor…'), findsOneWidget);
      finance.result.complete(const [
        Workspace(id: 'one', name: 'Personal', currency: 'HNL', role: 'owner'),
      ]);
      await tester.pump();
      expect(find.byType(PistoLoadingView), findsNothing);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      theme.dispose();
      await auth.events.close();
      await auth.recoveryEvents.close();
    },
  );
  testWidgets(
    'failed load keeps retry available instead of an endless splash',
    (tester) async {
      final finance = PendingWorkspaces();
      final auth = FakeAuth('user');
      final theme = ThemeController(persist: false);
      await tester.pumpWidget(
        MaterialApp(
          home: WorkspaceShell(repository: finance, auth: auth, theme: theme),
        ),
      );
      finance.result.completeError(Exception('Synthetic failure'));
      await tester.pumpAndSettle();
      expect(find.byType(PistoLoadingView), findsNothing);
      expect(find.text('Reintentar'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      theme.dispose();
      await auth.events.close();
      await auth.recoveryEvents.close();
    },
  );
}

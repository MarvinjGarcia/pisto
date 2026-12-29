import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/brand/marvs_signature.dart';
import 'package:money_manager/features/about/about_screen.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  Future<void> open(
    WidgetTester tester, {
    Future<String> Function()? version,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: AboutScreen(version: version)),
    ),
  );

  testWidgets('shows the name, the tagline and what the app keeps', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester, version: () async => 'Versión 9.9.9 (7)');
    await tester.pump();
    expect(find.bySemanticsLabel('Pisto'), findsOneWidget);
    expect(find.text('Tu pisto, en orden'), findsOneWidget);
    expect(find.text('Versión 9.9.9 (7)'), findsOneWidget);
    // Lo de abajo puede quedar fuera de una pantalla baja: se baja hasta ello.
    await tester.scrollUntilVisible(find.text('Desarrollado por'), 200);
    expect(find.byType(MarvsSignature), findsOneWidget);
    // Lo que de verdad guarda el teléfono, y cuándo se borra.
    expect(find.textContaining('guarda una copia cifrada'), findsOneWidget);
    expect(find.textContaining('se borra al cerrar sesión'), findsOneWidget);
    expect(find.textContaining('no guarda importes'), findsNothing);
    handle.dispose();
  });

  testWidgets('reads the installed version by default', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'Pisto',
      packageName: 'com.example.pisto',
      version: '1.4.0',
      buildNumber: '12',
      buildSignature: '',
    );
    await open(tester);
    await tester.pump();
    expect(find.text('Versión 1.4.0 (12)'), findsOneWidget);
  });

  testWidgets('fits at 200 % text', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: AboutScreen(version: () async => 'Versión 1.0.0 (1)'),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}

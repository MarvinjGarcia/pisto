import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/widgets/screen_title.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void main() {
  Future<void> render(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: pistoTheme(Brightness.light),
      home: Scaffold(body: child),
    ),
  );

  testWidgets('shows the module name as a semantic header', (tester) async {
    final handle = tester.ensureSemantics();
    await render(tester, const ScreenTitle('Movimientos'));
    expect(find.text('Movimientos'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Movimientos')),
      matchesSemantics(label: 'Movimientos', isHeader: true),
    );
    handle.dispose();
  });

  testWidgets('the title is 24 px: it says where you are without shouting', (
    tester,
  ) async {
    await render(tester, const ScreenTitle('Movimientos'));
    final style = tester.widget<Text>(find.text('Movimientos')).style!;
    expect(style.fontSize, 24);
    expect(style.fontWeight, FontWeight.w700);
  });

  testWidgets('without subtitle or action it is just the title', (
    tester,
  ) async {
    await render(tester, const ScreenTitle('Estadísticas'));
    expect(find.byType(Text), findsOneWidget);
    expect(find.byType(IconButton), findsNothing);
  });

  testWidgets('keeps the subtitle and the action next to the title', (
    tester,
  ) async {
    var taps = 0;
    await render(
      tester,
      ScreenTitle(
        'Cuentas',
        subtitle: 'Mi espacio · Cuentas y saldos',
        trailing: IconButton.filled(
          tooltip: 'Nueva cuenta',
          onPressed: () => taps++,
          icon: const Icon(LucideIcons.plus),
        ),
      ),
    );
    expect(find.text('Cuentas'), findsOneWidget);
    expect(find.text('Mi espacio · Cuentas y saldos'), findsOneWidget);
    await tester.tap(find.byTooltip('Nueva cuenta'));
    expect(taps, 1);
  });

  testWidgets('a long title wraps instead of overflowing next to an action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await render(
      tester,
      ScreenTitle(
        'Acerca de Pisto y de todo lo que hace por tu dinero',
        trailing: IconButton.filled(
          onPressed: () {},
          icon: const Icon(LucideIcons.plus),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}

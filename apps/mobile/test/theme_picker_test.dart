import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/widgets/empty_state.dart';
import 'package:money_manager/features/settings/theme_picker.dart';

void main() {
  testWidgets('tapping a mode slides the marker to it', (tester) async {
    final theme = ThemeController(persist: false);
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        home: Scaffold(
          body: SizedBox(width: 360, child: ThemePicker(theme: theme)),
        ),
      ),
    );
    expect(theme.mode, ThemeMode.system);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Modo Sistema')),
      isSemantics(isButton: true, isSelected: true),
    );

    await tester.tap(find.text('Oscuro'));
    await tester.pumpAndSettle();
    expect(theme.mode, ThemeMode.dark);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Modo Oscuro')),
      isSemantics(isButton: true, isSelected: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Modo Sistema')),
      isSemantics(isButton: true, isSelected: false),
    );
  });

  testWidgets('the coins fall once and then rest', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        home: const Scaffold(
          body: EmptyState(title: 'Nada aún', message: 'Empieza aquí.'),
        ),
      ),
    );
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    // Una sola vez: nada queda animándose en bucle.
    expect(tester.hasRunningAnimations, isFalse);
  });
}

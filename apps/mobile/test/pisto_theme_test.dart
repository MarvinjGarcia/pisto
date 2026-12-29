import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/brand/pisto_logo.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/semantic_colors.dart';
import 'package:money_manager/core/theme/tokens.g.dart';

void main() {
  for (final brightness in Brightness.values) {
    final palette = brightness == Brightness.dark
        ? PistoTokens.dark
        : PistoTokens.light;
    final theme = pistoTheme(brightness);

    group('theme $brightness', () {
      test('the colour scheme is built from the tokens, not from a seed', () {
        final scheme = theme.colorScheme;
        expect(scheme.primary, palette.action);
        expect(scheme.onPrimary, palette.onAction);
        expect(scheme.surface, palette.bg);
        expect(scheme.onSurface, palette.text);
        expect(scheme.onSurfaceVariant, palette.textMuted);
        expect(scheme.outlineVariant, palette.line);
        expect(scheme.error, palette.negative);
        expect(scheme.surfaceContainerLowest, palette.surface);
        expect(scheme.surfaceContainerHighest, palette.surfaceMuted);
        expect(theme.scaffoldBackgroundColor, palette.bg);
      });

      test('text uses the bundled Gabarito family', () {
        expect(PistoTokens.fontFamily, 'Gabarito');
        expect(theme.textTheme.bodyLarge?.fontFamily, 'Gabarito');
        expect(theme.textTheme.headlineMedium?.fontWeight, FontWeight.w700);
      });

      test('the semantic extension carries the same palette', () {
        final colors = theme.extension<PistoColors>()!;
        expect(colors.income, palette.income);
        expect(colors.negative, palette.negative);
        expect(colors.expense, palette.expense);
        expect(colors.actionText, palette.actionText);
        final mid = colors.lerp(
          brightness == Brightness.dark ? PistoColors.light : PistoColors.dark,
          .5,
        );
        expect(mid.income, isNot(colors.income));
      });

      test('the main button is yellow with ink text; links use the readable accent', () {
        final filled = theme.filledButtonTheme.style!;
        expect(filled.backgroundColor!.resolve({}), palette.action);
        expect(filled.foregroundColor!.resolve({}), palette.onAction);
        expect(
          theme.textButtonTheme.style!.foregroundColor!.resolve({}),
          palette.actionText,
        );
        expect(theme.floatingActionButtonTheme.backgroundColor, palette.action);
      });

      test('focus is drawn in ink, never in yellow', () {
        final border =
            theme.inputDecorationTheme.focusedBorder as UnderlineInputBorder;
        expect(border.borderSide.color, palette.text);
        expect(border.borderSide.width, greaterThanOrEqualTo(2));
        expect(theme.progressIndicatorTheme.color, palette.text);
      });

      test('fields are filled with a paper tone and have no outline', () {
        final fields = theme.inputDecorationTheme;
        expect(fields.filled, isTrue);
        expect(
          (fields.fillColor! as WidgetStateColor).resolve({}),
          palette.surfaceMuted,
        );
        // Sin contorno en reposo ni desactivado: solo el foco y el error dibujan
        // una línea (en tinta y en rojo).
        for (final border in [
          fields.border,
          fields.enabledBorder,
          fields.disabledBorder,
        ]) {
          expect(border, isA<UnderlineInputBorder>());
          expect((border! as UnderlineInputBorder).borderSide, BorderSide.none);
        }
        expect(
          (fields.errorBorder! as UnderlineInputBorder).borderSide.color,
          palette.negative,
        );
      });

      test('a selected list tile is ink on a tonal fill, never marigold', () {
        expect(theme.listTileTheme.selectedColor, palette.text);
        expect(theme.listTileTheme.selectedTileColor, palette.surfaceMuted);
      });

      test('the selected chip is an ink pill with no checkmark', () {
        expect(theme.chipTheme.showCheckmark, isFalse);
      });

      test('selection is an ink pill: selected chips and segments flip to paper text', () {
        final chip = theme.chipTheme;
        final label = chip.labelStyle!.color! as WidgetStateColor;
        expect(label.resolve({WidgetState.selected}), palette.bg);
        expect(label.resolve({}), palette.text);
        expect(chip.selectedColor, palette.text);
        final segment = theme.segmentedButtonTheme.style!;
        expect(
          segment.backgroundColor!.resolve({WidgetState.selected}),
          palette.text,
        );
        expect(
          segment.foregroundColor!.resolve({WidgetState.selected}),
          palette.bg,
        );
        expect(segment.backgroundColor!.resolve({}), palette.surface);
      });
    });
  }

  testWidgets('a selected chip really paints its label in the paper colour', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        home: Scaffold(
          body: Wrap(
            children: [
              ChoiceChip(
                label: const Text('ON'),
                selected: true,
                onSelected: (_) {},
              ),
              ChoiceChip(
                label: const Text('OFF'),
                selected: false,
                onSelected: (_) {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Color? colorOf(String text) =>
        DefaultTextStyle.of(tester.element(find.text(text))).style.color;
    expect(colorOf('ON'), PistoTokens.light.bg);
    expect(colorOf('OFF'), PistoTokens.light.text);
  });

  group('logo', () {
    test('the brand paths parse into the closed shapes of the kit', () {
      final word = parseBrandPath(
        'M0 0Q10 0 10 10 Q10 20 0 20 Q-10 20 -10 10 Q-10 0 0 0Z M2 5L4 5L4 7L2 7Z',
      );
      final bounds = word.getBounds();
      expect(bounds.width, greaterThan(10));
      expect(word.fillType, PathFillType.evenOdd);
      // Las curvas C son de la firma de marvs; lo demás se sigue rechazando.
      expect(
        parseBrandPath('M0 0C0 10 10 10 10 0Z').contains(const Offset(5, 5)),
        isTrue,
      );
      expect(() => parseBrandPath('M0 0A1 1 0 0 0 3 3'), throwsFormatException);
    });

    testWidgets('the wordmark keeps the proportion of the kit and says Pisto', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: PistoLogo(height: 40))),
        ),
      );
      final size = tester.getSize(find.byType(PistoLogo));
      expect(size.height, 40);
      // El D1 del kit v3: unas 2,66 veces más ancho que alto.
      expect(size.width / size.height, closeTo(2.66, .05));
      expect(find.bySemanticsLabel('Pisto'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the isotype is the simple p, not the word', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(child: PistoLogo(height: 40, isotype: true)),
          ),
        ),
      );
      final size = tester.getSize(find.byType(PistoLogo));
      // 192,67 × 242,67 en el kit v2: la p es más alta que ancha.
      expect(size.width / size.height, closeTo(192.67 / 242.67, .05));
      expect(size.height, 40);
    });
  });
}

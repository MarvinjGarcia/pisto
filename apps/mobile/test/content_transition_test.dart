import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/motion/content_transition.dart';

void main() {
  testWidgets(
    'steps reverse direction and rapid changes keep only current content',
    (tester) async {
      Future<void> show(int step, {bool reduced = false}) => tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: ContentTransition(
              changeKey: step,
              order: step,
              offset: const Offset(.045, 0),
              child: Text('Paso $step'),
            ),
          ),
        ),
      );
      SlideTransition slide() => tester.widget<SlideTransition>(
        find.descendant(
          of: find.byType(ContentTransition),
          matching: find.byType(SlideTransition),
        ),
      );
      await show(0);
      expect(slide().position.value, Offset.zero);
      await show(1);
      expect(slide().position.value.dx, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 80));
      expect(slide().position.value.dx, inExclusiveRange(0, .045));
      await show(2);
      await show(1);
      expect(slide().position.value.dx, lessThan(0));
      expect(find.text('Paso 2'), findsNothing);
      expect(find.text('Paso 1'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(slide().position.value, Offset.zero);
      await show(2);
      await show(2, reduced: true);
      expect(slide().position.value, Offset.zero);
      await show(0, reduced: true);
      expect(slide().position.value, Offset.zero);
    },
  );

  testWidgets(
    'filter transitions retain field focus and do not retain old private text',
    (tester) async {
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);
      Future<void> show(int filter, bool hidden) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ContentTransition(
              changeKey: filter,
              child: Column(
                children: [
                  TextField(controller: controller, focusNode: focus),
                  Text(hidden ? '••••' : 'L 123.45'),
                ],
              ),
            ),
          ),
        ),
      );
      await show(0, false);
      await tester.enterText(find.byType(TextField), 'comida');
      await show(1, false);
      expect(focus.hasFocus, isTrue);
      expect(controller.text, 'comida');
      await show(1, true);
      expect(find.text('L 123.45'), findsNothing);
      expect(find.text('••••'), findsOneWidget);
      await tester.pumpAndSettle();
    },
  );

  testWidgets('height transitions interpolate and reduced motion skips them', (
    tester,
  ) async {
    Future<void> show(double height, {bool reduced = false}) =>
        tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: Align(
                alignment: Alignment.topLeft,
                child: ContentResize(
                  child: SizedBox(width: 200, height: height),
                ),
              ),
            ),
          ),
        );
    await show(100);
    await show(300);
    await tester.pump(const Duration(milliseconds: 80));
    expect(
      tester.getSize(find.byType(AnimatedSize)).height,
      inExclusiveRange(100, 300),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(AnimatedSize)).height, 300);
    await show(100, reduced: true);
    await tester.pump();
    expect(find.byType(AnimatedSize), findsNothing);
    expect(tester.getSize(find.byType(ContentResize)).height, 100);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/accounts/account_color_picker.dart';

void main() {
  testWidgets(
    'hue survives black and becomes the chosen color when brightened',
    (tester) async {
      var color = '#000000';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => AccountColorPicker(
                color: color,
                onChanged: (value) => setState(() => color = value),
              ),
            ),
          ),
        ),
      );
      tester.widget<Slider>(find.byType(Slider).at(0)).onChanged!(2 / 3);
      await tester.pump();
      tester.widget<Slider>(find.byType(Slider).at(1)).onChanged!(1);
      await tester.pump();
      tester.widget<Slider>(find.byType(Slider).at(2)).onChanged!(1);
      await tester.pump();
      expect(color, '#0000ff');
      expect(find.text('#0000FF'), findsOneWidget);
    },
  );

  testWidgets(
    'palette updates synchronize sliders and locked controls cannot change',
    (tester) async {
      var color = '#ff0000';
      var enabled = true;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return AccountColorPicker(
                  color: color,
                  enabled: enabled,
                  onChanged: (value) => setState(() => color = value),
                );
              },
            ),
          ),
        ),
      );
      await tester.drag(find.byType(Slider).first, const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(color, isNot('#ff0000'));
      expect(color, matches(RegExp(r'^#[0-9a-f]{6}$')));
      update(() => color = '#00ff00');
      await tester.pumpAndSettle();
      expect(
        tester.widget<Slider>(find.byType(Slider).first).value,
        closeTo(1 / 3, .001),
      );
      update(() => enabled = false);
      await tester.pumpAndSettle();
      for (final slider in tester.widgetList<Slider>(find.byType(Slider))) {
        expect(slider.onChanged, isNull);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('color controls fit large text on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 844);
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
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: AccountColorPicker(color: '#35a8b2', onChanged: (_) {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

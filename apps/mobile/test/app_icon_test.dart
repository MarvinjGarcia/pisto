import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/brand/app_icon.dart';
import 'package:money_manager/core/theme/theme_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('plan', () {
    test('today first, then each season start and end for a year', () {
      final plan = appIconPlan('auto', DateTime(2026, 11, 29, 15, 30));
      expect(plan.first, (at: DateTime(2026, 11, 29), icon: null));
      expect(plan.skip(1).take(6).toList(), [
        (at: DateTime(2026, 12, 1), icon: 'navidad'),
        (at: DateTime(2027, 1, 7), icon: null),
        // Pascua de 2027: 28 de marzo (dos semanas antes, una después).
        (at: DateTime(2027, 3, 14), icon: 'verano'),
        (at: DateTime(2027, 4, 5), icon: null),
        (at: DateTime(2027, 9, 1), icon: 'patrio'),
        (at: DateTime(2027, 10, 1), icon: null),
      ]);
      // Todos al inicio del día.
      expect(plan.every((c) => c.at.hour == 0 && c.at.minute == 0), isTrue);
    });

    test('in the middle of a season, today already has its icon', () {
      final plan = appIconPlan('auto', DateTime(2026, 12, 24));
      expect(plan.first.icon, 'navidad');
      expect(plan[1], (at: DateTime(2027, 1, 7), icon: null));
    });

    test('a chosen season or none means one fixed icon', () {
      expect(appIconPlan('verano', DateTime(2026, 11, 29)), [
        (at: DateTime(2026, 11, 29), icon: 'verano'),
      ]);
      expect(appIconPlan(ThemeController.seasonNone, DateTime(2026, 12, 2)), [
        (at: DateTime(2026, 12, 2), icon: null),
      ]);
    });
  });

  group('sync', () {
    const channel = MethodChannel('pisto/app_icon');
    late List<Object?> sent;

    setUp(() {
      sent = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            expect(call.method, 'plan');
            sent.add(jsonDecode(call.arguments as String));
            return null;
          });
    });

    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    test(
      'sends the plan once, and again when the season setting changes',
      () async {
        final theme = ThemeController(persist: false);
        final sync = AppIconSync(
          theme,
          clock: () => DateTime(2026, 11, 29),
          enabled: true,
        )..start();
        await pumpEventQueue();
        expect(sent, hasLength(1));
        final first = (sent.single as List).first as Map;
        expect(first['icon'], '');
        expect(first['at'], DateTime(2026, 11, 29).millisecondsSinceEpoch);

        // Otro ajuste del tema (el modo) no cambia el plan: no se vuelve a mandar.
        await theme.setMode(theme.mode);
        await pumpEventQueue();
        expect(sent, hasLength(1));

        await theme.setSeason('navidad');
        await pumpEventQueue();
        expect(sent, hasLength(2));
        expect(sent.last, [
          {
            'at': DateTime(2026, 11, 29).millisecondsSinceEpoch,
            'icon': 'navidad',
          },
        ]);
        sync.dispose();
        theme.dispose();
      },
    );

    test('off Android nothing is sent', () async {
      final theme = ThemeController(persist: false);
      AppIconSync(theme, enabled: false).start();
      await pumpEventQueue();
      expect(sent, isEmpty);
      theme.dispose();
    });
  });
}

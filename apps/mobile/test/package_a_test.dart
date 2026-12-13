import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/avatar/avatar.dart';
import 'package:money_manager/core/brand/boot_curtain.dart';
import 'package:money_manager/core/motion/row_motion.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/widgets/money_text.dart';
import 'package:money_manager/features/home/home_wallet.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child, {bool still = false}) => MaterialApp(
  theme: pistoTheme(Brightness.light),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: still),
    child: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

Account _account(String id, int balance) => Account(
  id: id,
  name: 'Cuenta $id',
  currency: 'HNL',
  balance: BigInt.from(balance),
  included: true,
  archived: false,
  kind: 'bank',
);

void main() {
  testWidgets('the total waits for the boot curtain before counting', (
    tester,
  ) async {
    BootCurtain.holding.value = true;
    addTearDown(() => BootCurtain.holding.value = false);
    await tester.pumpWidget(
      _app(MoneyText(BigInt.from(150000), 'HNL', countOnAppear: true)),
    );
    await tester.pump(const Duration(seconds: 2));
    // Detrás de la cortina sigue en cero.
    expect(find.textContaining('1,500'), findsNothing);
    BootCurtain.holding.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('1,500'), findsNothing, reason: 'va contando');
    await tester.pumpAndSettle();
    expect(find.textContaining('1,500'), findsOneWidget);
  });

  testWidgets('a new movement drops its amount on its card', (tester) async {
    var accounts = [_account('a', 100000), _account('b', 50000)];
    late StateSetter update;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return HomeWallet(
              accounts: accounts,
              selected: 'a',
              onSelected: (_) {},
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    update(() => accounts = [_account('a', 87500), _account('b', 50000)]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.textContaining('125.00'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.textContaining('125.00'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with reduced animations nothing drops', (tester) async {
    var accounts = [_account('a', 100000)];
    late StateSetter update;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return HomeWallet(
              accounts: accounts,
              selected: 'a',
              onSelected: (_) {},
            );
          },
        ),
        still: true,
      ),
    );
    await tester.pumpAndSettle();
    update(() => accounts = [_account('a', 87500)]);
    await tester.pump();
    expect(find.textContaining('125.00'), findsNothing);
  });

  testWidgets('a row opens when it enters and closes before leaving', (
    tester,
  ) async {
    Completer<void>? leaving;
    late StateSetter update;
    const row = SizedBox(height: 60, child: Text('Farmacia'));
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return RowMotion(entering: true, leaving: leaving, child: row);
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getSize(find.byType(RowMotion)).height, lessThan(60));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(RowMotion)).height, 60);
    update(() => leaving = Completer<void>());
    await tester.pump(const Duration(milliseconds: 100));
    expect(leaving!.isCompleted, isFalse);
    await tester.pumpAndSettle();
    expect(leaving!.isCompleted, isTrue);
    expect(tester.getSize(find.byType(RowMotion)).height, 0);
  });

  testWidgets('with reduced animations a leaving row lets go at once', (
    tester,
  ) async {
    final leaving = Completer<void>();
    await tester.pumpWidget(
      _app(
        RowMotion(leaving: leaving, child: const Text('Farmacia')),
        still: true,
      ),
    );
    await tester.pump();
    expect(leaving.isCompleted, isTrue);
  });

  group('avatar', () {
    testWidgets('the picker saves the drawing and the color on the phone', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final store = AvatarStore();
      await store.load();
      await tester.pumpWidget(
        _app(
          Column(
            children: [
              PistoAvatar(initial: 'M', store: store),
              AvatarPicker(initial: 'M', store: store),
            ],
          ),
        ),
      );
      expect(find.text('M'), findsWidgets);
      await tester.tap(find.byKey(avatarArtKey('jaguar')));
      await tester.tap(find.byKey(avatarColorKey(3)));
      await tester.pumpAndSettle();
      expect(store.art, 'jaguar');
      expect(store.colorIndex, 3);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('pisto.avatar'), 'jaguar|3');

      // Otra vez la app: vuelve lo guardado.
      final again = AvatarStore();
      await again.load();
      expect(again.art, 'jaguar');
      expect(again.colorIndex, 3);

      await tester.tap(find.byKey(const ValueKey('avatar-initial')));
      await tester.pumpAndSettle();
      expect(store.art, isNull);
    });

    test('an odd saved value falls back to the initial', () async {
      SharedPreferences.setMockInitialValues({'pisto.avatar': 'x|99'});
      final store = AvatarStore();
      await store.load();
      expect(store.art, isNull);
      expect(store.colorIndex, avatarColors.length - 1);
    });
  });
}

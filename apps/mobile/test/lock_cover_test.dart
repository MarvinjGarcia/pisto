import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/auth/lock_cover.dart';

void main() {
  var built = 0, taps = 0;
  Widget app(bool locked, {bool still = false}) => MaterialApp(
    builder: (context, home) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: still),
      child: home!,
    ),
    home: Stack(
      fit: StackFit.expand,
      children: [
        Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => taps++,
              child: const Text('Billetera'),
            ),
          ),
        ),
        LockCover(
          locked: locked,
          builder: (context) {
            built++;
            return const Scaffold(body: Center(child: Text('Bloqueada')));
          },
        ),
      ],
    ),
  );
  setUp(() => built = taps = 0);

  double opacity(WidgetTester tester) => tester
      .widget<FadeTransition>(
        find
            .ancestor(
              of: find.text('Bloqueada'),
              matching: find.byType(FadeTransition),
            )
            .first,
      )
      .opacity
      .value;

  testWidgets('never locked: builds nothing at all', (tester) async {
    await tester.pumpWidget(app(false));
    expect(built, 0);
    expect(find.text('Bloqueada'), findsNothing);
    await tester.tap(find.text('Billetera'));
    expect(taps, 1);
  });

  testWidgets('covers at once and fades away over the app on unlock', (
    tester,
  ) async {
    await tester.pumpWidget(app(false));
    await tester.pumpWidget(app(true));
    // Al bloquear no hay transición: lo de debajo deja de verse en el acto.
    expect(opacity(tester), 1);
    expect(find.text('Bloqueada').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Billetera'), warnIfMissed: false);
    expect(taps, 0);

    final locked = tester.getRect(find.text('Bloqueada'));
    await tester.pumpWidget(app(false));
    await tester.pump(LockCover.duration ~/ 2);
    expect(opacity(tester), inExclusiveRange(0, 1));
    // Se abre hacia quien mira: mientras se apaga, se agranda a la vista.
    expect(
      tester.getRect(find.text('Bloqueada')).width,
      greaterThan(locked.width * 1.05),
    );
    // Mientras se va ya no estorba: ni toques ni lectores de pantalla.
    await tester.tap(find.text('Billetera'));
    expect(taps, 1);
    expect(
      tester
          .widget<ExcludeSemantics>(
            find
                .ancestor(
                  of: find.text('Bloqueada'),
                  matching: find.byType(ExcludeSemantics),
                )
                .first,
          )
          .excluding,
      isTrue,
    );
    await tester.pumpAndSettle();
    expect(find.text('Bloqueada'), findsNothing);
  });

  testWidgets('locking again mid-fade covers at once', (tester) async {
    await tester.pumpWidget(app(true));
    await tester.pumpWidget(app(false));
    await tester.pump(LockCover.duration ~/ 2);
    expect(opacity(tester), lessThan(1));
    await tester.pumpWidget(app(true));
    expect(opacity(tester), 1);
    expect(find.text('Bloqueada').hitTestable(), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(opacity(tester), 1);
    expect(find.text('Bloqueada'), findsOneWidget);
  });

  testWidgets('with reduced motion it is gone at once', (tester) async {
    await tester.pumpWidget(app(true, still: true));
    await tester.pumpWidget(app(false, still: true));
    await tester.pump();
    expect(find.text('Bloqueada'), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
  });
}

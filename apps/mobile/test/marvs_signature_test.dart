import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/brand/marvs_signature.dart';
import 'package:money_manager/core/brand/pisto_loading.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/about/about_screen.dart';

import 'capture_helpers.dart';

void main() {
  const canvas = ValueKey('firma-canvas');

  setUpAll(() async {
    for (final (family, file) in [
      ('Gabarito', 'assets/fonts/Gabarito-Regular.ttf'),
      (
        'packages/lucide_icons_flutter/Lucide',
        'packages/lucide_icons_flutter/assets/lucide.ttf',
      ),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(file))).load();
    }
  });

  Future<void> open(
    WidgetTester tester,
    Widget home, {
    Brightness brightness = Brightness.light,
    Size size = const Size(412, 915),
  }) async {
    // La densidad de un teléfono: la firma completa se decodifica a ese tamaño.
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: canvas,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: pistoTheme(brightness),
          home: Scaffold(body: home),
        ),
      ),
    );
  }

  /// Con `--dart-define=PISTO_CAPTURES=<carpeta>` guarda la imagen para mirarla.
  Future<void> capture(WidgetTester tester, String name) =>
      saveCapture(tester, find.byKey(canvas), 'firma/$name', pixelRatio: 2);

  /// Lo que se ve de la firma en la pantalla de arranque.
  double shown(WidgetTester tester) => tester
      .widgetList<Widget>(
        find.ancestor(
          of: find.byType(MarvsSignature),
          matching: find.byWidgetPredicate(
            (w) => w is Opacity || w is AnimatedOpacity,
          ),
        ),
      )
      .fold(
        1,
        (all, w) =>
            all * (w is Opacity ? w.opacity : (w as AnimatedOpacity).opacity),
      );

  for (final brightness in Brightness.values) {
    testWidgets('signs the credits once, at the end, in ${brightness.name}', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(
        tester,
        AboutScreen(version: () async => 'Versión 1.0.0 (3)'),
        brightness: brightness,
      );
      await tester.pumpAndSettle();
      await capture(tester, 'acerca-${brightness.name}-arriba');
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pumpAndSettle();
      final sign = tester.widget<Image>(
        find.descendant(
          of: find.byType(MarvsSignature),
          matching: find.byType(Image),
        ),
      );
      await tester.runAsync(
        () => precacheImage(
          sign.image,
          tester.element(find.byType(MarvsSignature)),
        ),
      );
      await tester.pumpAndSettle();
      await capture(tester, 'acerca-${brightness.name}');
      expect(
        find.bySemanticsLabel('Desarrollado por marvs software'),
        findsOneWidget,
      );
      // Completa, con Bony, y la versión que toca sobre ese fondo.
      final image = find.descendant(
        of: find.byType(MarvsSignature),
        matching: find.byType(Image),
      );
      final file = brightness == Brightness.dark ? 'oscuro' : 'claro';
      expect(
        ((tester.widget<Image>(image).image as ResizeImage).imageProvider
                as AssetImage)
            .assetName,
        'assets/marvs/principal-$file.png',
      );
      final mark = tester.getRect(image);
      expect(mark.width, 200);
      expect(mark.size.aspectRatio, closeTo(773 / 185, .01));
      // El aire que pide su manual.
      expect(
        mark.top - tester.getRect(find.text('Desarrollado por')).bottom,
        greaterThanOrEqualTo(15),
      );
      expect(
        mark.top,
        greaterThan(
          tester.getRect(find.textContaining('Iconos Lucide')).bottom,
        ),
      );
      handle.dispose();
    });

    testWidgets('seals the opening screen in ${brightness.name}', (
      tester,
    ) async {
      PistoBrandIntro.resetEntry();
      PeekingCards.reset();
      addTearDown(PistoBrandIntro.resetEntry);
      addTearDown(PeekingCards.reset);
      await open(tester, const PistoLoadingView(), brightness: brightness);
      expect(shown(tester), 0);
      await tester.pump(PistoBrandIntro.entryDuration * .4);
      expect(shown(tester), 1);
      await capture(tester, 'arranque-${brightness.name}-a');
      await tester.pump(PistoBrandIntro.entryDuration * .7);
      await capture(tester, 'arranque-${brightness.name}-b');
      // Solo el nombre, más pequeño que el logotipo de Pisto.
      expect(
        find.descendant(
          of: find.byType(MarvsSignature),
          matching: find.byType(Image),
        ),
        findsNothing,
      );
      expect(
        MarvsSignature.nameWidth,
        lessThan(tester.getSize(find.byType(PistoBrandIntro)).width * .6),
      );
      // Encima de las tarjetas que asoman, sin tocarlas ni tocar el mensaje.
      final sign = tester.getRect(find.byType(MarvsSignature));
      expect(
        sign.bottom,
        lessThan(tester.getRect(find.byType(PeekingCards)).top),
      );
      expect(
        sign.top,
        greaterThan(tester.getRect(find.text('Preparando tu espacio…')).bottom),
      );
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('fits a narrow phone with large text', (tester) async {
    await open(
      tester,
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: AboutScreen(version: () async => 'Versión 1.0.0 (3)'),
      ),
      size: const Size(320, 640),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(MarvsSignature), 300);
    await tester.pumpAndSettle();
    final mark = tester.getRect(
      find.descendant(
        of: find.byType(MarvsSignature),
        matching: find.byType(Image),
      ),
    );
    expect(mark.left, greaterThanOrEqualTo(0));
    expect(mark.right, lessThanOrEqualTo(320));
    expect(mark.size.aspectRatio, closeTo(773 / 185, .01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaves the long wait to the mascot and its buttons', (
    tester,
  ) async {
    PistoBrandIntro.resetEntry();
    addTearDown(PistoBrandIntro.resetEntry);
    await open(tester, const PistoLoadingView(slow: true));
    await tester.pump(PistoBrandIntro.entryDuration);
    expect(shown(tester), 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('does not crowd a low screen', (tester) async {
    await open(tester, const PistoLoadingView(), size: const Size(360, 520));
    expect(find.byType(MarvsSignature), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}

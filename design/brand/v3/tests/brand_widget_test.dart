import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../integration/flutter/pisto_brand_v3.dart';

void main() {
  testWidgets('All selected seasons render with a stable frame', (
    tester,
  ) async {
    for (final isotype in [false, true]) {
      Size? first;
      for (final season in PistoBrandSeason.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: PistoBrandV3(height: 64, isotype: isotype, season: season),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final size = tester.getSize(find.byType(PistoBrandV3));
        first ??= size;
        expect(size, first);
        expect(size.height, 64);
        expect(size.width, greaterThan(0));
      }
    }
  });

  testWidgets('Splash respects reduced motion and completes without a timer', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Center(
            child: PistoV3SplashMark(season: PistoBrandSeason.navidad),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(PistoBrandV3), findsOneWidget);
    expect(brandSeasonFromId('navidad'), PistoBrandSeason.navidad);
    expect(brandSeasonFromId(null), PistoBrandSeason.none);
  });
}

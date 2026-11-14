import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/brand/brand_paths.g.dart';
import 'package:money_manager/core/brand/brand_seasons.g.dart';
import 'package:money_manager/core/brand/pisto_logo.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';

void main() {
  Future<Size> logoSize(
    WidgetTester tester, {
    String? season,
    bool seasonal = true,
    bool isotype = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light, season: season),
        home: Center(
          child: PistoLogo(height: 64, isotype: isotype, seasonal: seasonal),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    return tester.getSize(find.byType(PistoLogo));
  }

  test('every token season has an accessory that sits on the p', () {
    expect(
      brandSeasonLayers.keys,
      containsAll(['patrio', 'navidad', 'verano']),
    );
    final p = parseBrandPath(isotypePathData).getBounds();
    for (final MapEntry(key: season, value: layers)
        in brandSeasonLayers.entries) {
      expect(layers, isNotEmpty, reason: season);
      for (final (data, color) in layers) {
        final bounds = parseBrandPath(data).getBounds();
        expect(bounds.isEmpty, isFalse, reason: season);
        // Encima de la p, no suelto en otro lado del dibujo.
        expect(bounds.overlaps(p), isTrue, reason: season);
        expect(color >> 24, 0xFF, reason: '$season: color opaco');
      }
    }
  });

  testWidgets('every season paints in both marks at a stable height', (
    tester,
  ) async {
    for (final isotype in [false, true]) {
      for (final season in [null, ...brandSeasonLayers.keys]) {
        final size = await logoSize(tester, season: season, isotype: isotype);
        expect(size.height, 64);
        expect(size.width, greaterThan(isotype ? 30 : 128), reason: '$season');
      }
    }
  });

  testWidgets('without seasonal the mark stays plain', (tester) async {
    final plain = await logoSize(tester, seasonal: false);
    final themed = await logoSize(tester, season: 'navidad', seasonal: false);
    expect(themed, plain);
  });
}

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// La carpeta de `--dart-define=PISTO_CAPTURES=<carpeta>`; vacía si no se pide.
const captureFolder = String.fromEnvironment('PISTO_CAPTURES');

/// Guarda en `<carpeta>/<name>.png` lo que pinta el `RepaintBoundary` que
/// encuentra [target], para mirarlo. Sin la carpeta no hace nada: las pruebas
/// corren igual con o sin ella.
Future<void> saveCapture(
  WidgetTester tester,
  Finder target,
  String name, {
  double pixelRatio = 1,
}) async {
  if (captureFolder.isEmpty) return;
  await tester.runAsync(() async {
    final image = await tester
        .renderObject<RenderRepaintBoundary>(target)
        .toImage(pixelRatio: pixelRatio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$captureFolder/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

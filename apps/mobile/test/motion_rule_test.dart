import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// La regla de movimiento de la app: ninguna animación propia ignora «reducir
/// animaciones». Esta prueba vigila que un archivo nuevo con animaciones use las
/// ayudas de `core/motion` (`motionDuration` o `reduceMotion`).
void main() {
  test('every file that animates honours reduced motion', () {
    final animates = RegExp(
      r'AnimationController\(|TweenAnimationBuilder|Hero\(|'
      r'Animated(Container|Opacity|Align|Padding|Positioned|Scale|Size|Switcher|'
      r'CrossFade|Slide|Rotation|DefaultTextStyle|PhysicalModel)\(',
    );
    final offenders = <String>[];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    for (final file in files) {
      final text = file.readAsStringSync();
      if (!animates.hasMatch(text)) continue;
      if (!text.contains('motionDuration(') &&
          !text.contains('reduceMotion(')) {
        offenders.add(file.path);
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'Estos archivos animan sin consultar «reducir animaciones»: use '
          'motionDuration() o reduceMotion() de core/motion/motion.dart.',
    );
  });

  test('the rule is able to see the animations it protects', () {
    // Si la lista de archivos que animan quedara vacía, la prueba de arriba no
    // vigilaría nada.
    final animating = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where(
          (file) => file.readAsStringSync().contains('AnimationController('),
        );
    expect(animating.length, greaterThanOrEqualTo(4));
  });
}

import 'dart:async';

import 'package:money_manager/core/brand/boot_curtain.dart';

/// Para todas las pruebas: sin la cortina del arranque, que esperaría la
/// entrada de la marca antes de dejar ver Inicio.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  BootCurtain.enabled = false;
  await testMain();
}

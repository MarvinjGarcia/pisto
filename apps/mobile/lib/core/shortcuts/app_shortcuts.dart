import 'package:quick_actions/quick_actions.dart';

/// Acceso directo del icono de la app (mantener pulsado): «Registrar gasto».
///
/// Es una costura para poder probar el shell sin el plugin: la implementación
/// real usa `quick_actions`; las pruebas inyectan una falsa.
abstract class AppShortcuts {
  /// Tipo del acceso directo que abre el registro rápido.
  static const addExpense = 'add_expense';

  /// Empieza a escuchar. También entrega el acceso que abrió la app en frío.
  void listen(void Function(String type) onAction);

  /// Muestra u oculta «Registrar gasto» (solo para quien puede escribir).
  Future<void> setAvailable(bool available);
}

/// Implementación con `quick_actions`. Si la plataforma no lo soporta (web,
/// escritorio, pruebas) simplemente no hace nada.
class PlatformShortcuts implements AppShortcuts {
  const PlatformShortcuts();
  static const _quick = QuickActions();

  @override
  void listen(void Function(String type) onAction) {
    _guard(() => _quick.initialize(onAction));
  }

  @override
  Future<void> setAvailable(bool available) => _guard(
    () => available
        ? _quick.setShortcutItems(const [
            ShortcutItem(
              type: AppShortcuts.addExpense,
              localizedTitle: 'Registrar gasto',
              icon: 'ic_shortcut_add',
            ),
          ])
        : _quick.clearShortcutItems(),
  );

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      /* Los accesos directos son un extra: sin ellos la app funciona igual. */
    }
  }
}

import 'package:flutter/material.dart';

import 'money_format.dart';
import 'usage_store.dart';

/// Lo que se ve en lugar de un importe oculto.
const maskedAmount = '••••';

/// Qué se oculta cuando la persona quiere mirar la app sin enseñar su dinero.
/// Son dos preferencias de **este dispositivo** (no son datos financieros):
///
/// - [hideTotals]: los **saldos y totales** — el saldo total y el de cada
///   cuenta, ingresos, gastos y neto del mes, las cifras de Estadísticas y los
///   totales de una búsqueda de Movimientos. Es lo que alterna el ojo de Inicio.
/// - [hideAmounts]: los **importes de cada movimiento** — filas, detalle,
///   revisiones y el neto de cada día. Va aparte porque sin importes la lista
///   pierde casi todo su uso; es para cuando la pantalla se va a ver de lado.
///
/// Se guardan en el dispositivo y se recuerdan entre sesiones.
class PrivacyController extends ChangeNotifier {
  PrivacyController([this._store]);

  final UsageStore? _store;
  bool _hideTotals = false, _hideAmounts = false;

  bool get hideTotals => _hideTotals;
  bool get hideAmounts => _hideAmounts;

  /// Hay dónde guardar y cambiar las preferencias (en las pruebas de una pantalla
  /// suelta no hay controlador y no se ofrece el ojo ni los interruptores).
  bool get enabled => true;

  /// Lee lo guardado. Si falla, todo se muestra.
  Future<void> load() async {
    final store = _store;
    if (store == null) return;
    final totals = await store.hideBalances();
    final amounts = await store.hideAmounts();
    if (totals == _hideTotals && amounts == _hideAmounts) return;
    _hideTotals = totals;
    _hideAmounts = amounts;
    notifyListeners();
  }

  void setHideTotals(bool value) {
    if (value == _hideTotals) return;
    _hideTotals = value;
    notifyListeners();
    _store?.saveHideBalances(value);
  }

  void setHideAmounts(bool value) {
    if (value == _hideAmounts) return;
    _hideAmounts = value;
    notifyListeners();
    _store?.saveHideAmounts(value);
  }

  void toggleTotals() => setHideTotals(!_hideTotals);

  /// Un saldo o un total: «••••» si están ocultos.
  String total(BigInt value, String currency, {bool signed = false}) =>
      _hideTotals
      ? maskedAmount
      : formatAmount(value, currency, signed: signed);

  /// Una cifra que resume movimientos (el total de una búsqueda): se oculta con
  /// cualquiera de las dos preferencias, porque delata lo mismo que ellas.
  String summary(BigInt value, String currency) => _hideTotals || _hideAmounts
      ? maskedAmount
      : formatAmount(value, currency);

  /// El importe de un movimiento: «••••» si están ocultos.
  String amount(BigInt value, String currency, {bool signed = false}) =>
      _hideAmounts
      ? maskedAmount
      : formatAmount(value, currency, signed: signed);
}

/// Controlador de las pantallas que no están dentro de la app (pruebas de una
/// pantalla suelta): nada se oculta y nada se puede cambiar.
class _NoPrivacy extends PrivacyController {
  @override
  bool get enabled => false;
  @override
  Future<void> load() async {}
  @override
  void setHideTotals(bool value) {}
  @override
  void setHideAmounts(bool value) {}
}

/// Reparte el [PrivacyController] a toda la app (también a las hojas y los
/// diálogos, porque se coloca por encima del navegador).
class PrivacyScope extends InheritedNotifier<PrivacyController> {
  const PrivacyScope({
    super.key,
    required PrivacyController controller,
    required super.child,
  }) : super(notifier: controller);

  static final PrivacyController _none = _NoPrivacy();

  /// El controlador vigente; la pantalla se reconstruye cuando cambia.
  static PrivacyController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PrivacyScope>()?.notifier ??
      _none;
}

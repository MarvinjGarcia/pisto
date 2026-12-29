import 'package:flutter/foundation.dart';

import 'api/api_client.dart';

/// La lista de un catálogo (cuentas, categorías) y lo que se le hace.
///
/// [loading] es solo la espera sin nada que enseñar: la primera vez o tras un
/// error. Volver a pedirla con la lista ya en pantalla no la quita: se cambia
/// por la nueva al llegar, y quien la mira conserva dónde iba.
///
/// [error] tampoco la quita: solo existe si no hay nada que enseñar. Con la lista
/// en pantalla, si ponerla al día falla queda en [failure] para decirlo aparte.
class CatalogController<T> extends ChangeNotifier {
  CatalogController(this.fetch);
  final Future<List<T>> Function() fetch;
  List<T> items = [];
  bool loading = true, _loaded = false, _disposed = false;
  String? error;

  /// Por qué falló lo último, con la lista ya en pantalla.
  String? failure;
  int _generation = 0;

  static String _text(Object cause) => cause is ApiException
      ? cause.message
      : 'No pudimos completar la operación. Inténtalo de nuevo.';

  Future<void> load() async {
    if (_disposed) return;
    final generation = ++_generation;
    loading = !_loaded;
    error = failure = null;
    notifyListeners();
    try {
      final result = await fetch();
      if (_disposed || generation != _generation) return;
      items = result;
      _loaded = true;
    } catch (cause) {
      if (_disposed || generation != _generation) return;
      _loaded ? failure = _text(cause) : error = _text(cause);
    } finally {
      if (!_disposed && generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  /// Uno que ya se sabe cómo quedó: se ve al momento, sin esperar a la lista
  /// nueva. [same] reconoce al de antes; si no estaba, se añade.
  void put(T item, bool Function(T) same) {
    if (_disposed) return;
    // Una lista pedida antes de esto traería el de antes.
    _generation++;
    final index = items.indexWhere(same);
    items = [...items];
    index < 0 ? items.add(item) : items[index] = item;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}

import 'package:flutter/foundation.dart';

class CatalogController<T> extends ChangeNotifier {
  CatalogController(this.fetch);
  final Future<List<T>> Function() fetch;
  List<T> items = [];
  bool loading = true, writing = false, _disposed = false;
  String? error;
  int _generation = 0;
  Future<void> load() async {
    if (_disposed || writing) return;
    final generation = ++_generation;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await fetch();
      if (_disposed || generation != _generation) return;
      items = result;
    } catch (cause) {
      if (!_disposed && generation == _generation) error = cause.toString();
    } finally {
      if (!_disposed && generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<bool> mutate(Future<void> Function() operation) async {
    if (_disposed || loading || writing) return false;
    writing = true;
    error = null;
    notifyListeners();
    try {
      await operation();
      if (_disposed) return false;
      writing = false;
      await load();
      return true;
    } catch (cause) {
      if (!_disposed) error = cause.toString();
      return false;
    } finally {
      if (!_disposed) {
        writing = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}

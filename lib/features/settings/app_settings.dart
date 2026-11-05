import 'package:flutter/foundation.dart';

import '../../core/storage/json_store.dart';

/// Preferências deste aparelho. Ficam guardadas mesmo depois de sair da conta.
class AppSettings extends ChangeNotifier {
  AppSettings([JsonStore? store]) : _store = store ?? JsonStore();

  static const _file = 'settings';

  final JsonStore _store;

  bool _reducedMotion = false;

  bool get reducedMotion => _reducedMotion;

  Future<void> load() async {
    final saved = await _store.read(_file);
    if (saved is Map) _reducedMotion = saved['reducedMotion'] == true;
    notifyListeners();
  }

  Future<void> setReducedMotion(bool value) async {
    _reducedMotion = value;
    notifyListeners();
    await _store.write(_file, {'reducedMotion': value});
  }
}

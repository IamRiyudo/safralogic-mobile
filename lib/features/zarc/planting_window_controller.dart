import 'package:flutter/foundation.dart';

import 'planting_window_models.dart';
import 'planting_window_repository.dart';

/// Carrega a janela de plantio de um talhão e guarda o grupo de solo escolhido
/// na tela. Resposta que chega fora de ordem (a pessoa trocou o solo de novo) é
/// descartada; falha de rede mantém a janela que já estava na tela.
class PlantingWindowController extends ChangeNotifier {
  PlantingWindowController(this._repo, {required this.fieldId});

  final PlantingWindowRepository _repo;
  final int fieldId;

  PlantingWindow? _window;
  Object? _error;
  bool _loading = false;
  int? _soilCode;
  int _token = 0;

  PlantingWindow? get window => _window;
  Object? get error => _error;
  bool get loading => _loading;
  int? get soilCode => _soilCode;

  Future<void> load() => _fetch();

  /// `null` volta ao grupo do laudo.
  Future<void> chooseSoil(int? code) {
    _soilCode = code;
    return _fetch();
  }

  Future<void> _fetch() async {
    final token = ++_token;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final result = await _repo.window(fieldId, soilCode: _soilCode);
      if (token != _token) return;
      _window = result;
    } on Object catch (e) {
      if (token != _token) return;
      _error = e;
    }
    _loading = false;
    notifyListeners();
  }
}

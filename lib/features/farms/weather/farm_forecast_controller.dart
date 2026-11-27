import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import 'farm_forecast_models.dart';
import 'farm_forecast_repository.dart';

enum FarmForecastState { loading, ready, noDays, unavailable, offline, failed }

/// Estado do card "Previsão do tempo" da fazenda. Resposta que chega fora de ordem
/// (a pessoa tocou em Tentar de novo duas vezes) é descartada; falha mantém a
/// previsão que já estava na tela.
class FarmForecastController extends ChangeNotifier {
  FarmForecastController(this._repo, {required this.farmId});

  final FarmForecastRepository _repo;
  final int farmId;

  FarmForecast? _forecast;
  Object? _error;
  bool _loading = true;
  int _token = 0;

  FarmForecast? get forecast => _forecast;
  Object? get error => _error;

  FarmForecastState get state {
    final f = _forecast;
    if (f == null) {
      if (_loading) return FarmForecastState.loading;
      return _error != null && isNetworkError(_error!)
          ? FarmForecastState.offline
          : FarmForecastState.failed;
    }
    if (!f.available) return FarmForecastState.unavailable;
    return f.days.isEmpty ? FarmForecastState.noDays : FarmForecastState.ready;
  }

  Future<void> load() async {
    final token = ++_token;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final result = await _repo.forecast(farmId);
      if (token != _token) return;
      _forecast = result;
    } on Object catch (e) {
      if (token != _token) return;
      _error = e;
    }
    _loading = false;
    notifyListeners();
  }
}

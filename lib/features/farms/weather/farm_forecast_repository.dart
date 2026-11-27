import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/api/api_client.dart';
import '../../../core/sync/engine/weather_local_store.dart';
import 'farm_forecast_models.dart';

/// A previsão da fazenda (`GET /weather/farms/{id}/forecast`), a mesma do web. É a
/// fonte única do endereço e da guarda no aparelho: o card da ficha e o risco da
/// operação leem por aqui. O backend não sincroniza o clima, então a leitura é
/// online; a cópia guardada (a mesma que o risco da operação usa) cobre a falta de sinal.
class FarmForecastRepository {
  FarmForecastRepository(this._dio, this._local, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final Dio _dio;
  final WeatherLocalStore _local;
  final DateTime Function() _clock;

  /// Com sinal, baixa e guarda; sem sinal, devolve a última guardada ([FarmForecast.fromDevice]).
  /// Sem sinal e sem cópia, repassa o erro.
  Future<FarmForecast> forecast(int farmId) async {
    try {
      return await _download(farmId);
    } on DioException catch (e) {
      if (!isNetworkError(e)) rethrow;
      final stored = await _local.forecastOf(farmId);
      if (stored == null) rethrow;
      final days = (jsonDecode(stored.daysJson) as List).whereType<Map<String, dynamic>>();
      return FarmForecast(
        available: true,
        fetchedAt: stored.fetchedAt,
        fromDevice: true,
        days: days.map(FarmForecastDay.fromJson).toList(),
      );
    }
  }

  /// Baixa do servidor e guarda quando o provedor entregou dias; `UNAVAILABLE` não
  /// apaga a cópia que já existe. A hora guardada é a do download.
  Future<FarmForecast> _download(int farmId) async {
    final response = await _dio.get<Map<String, dynamic>>('/weather/farms/$farmId/forecast');
    final body = response.data ?? const <String, dynamic>{};
    final forecast = FarmForecast.fromJson(body);
    final days = body['days'];
    if (forecast.available && days is List && days.isNotEmpty) {
      await _local.saveForecast(farmId, _clock(), jsonEncode(days));
    }
    return forecast;
  }
}

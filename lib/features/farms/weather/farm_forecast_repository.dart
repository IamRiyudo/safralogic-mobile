import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/api/api_client.dart';
import '../../../core/sync/engine/local_data.dart';
import 'farm_forecast_models.dart';

/// A previsão da fazenda (`GET /weather/farms/{id}/forecast`), a mesma do web. O
/// backend não sincroniza o clima: a leitura é online. A exceção é a cópia que o app
/// já guarda no aparelho (a mesma que o risco da operação usa): com sinal ela é
/// renovada; sem sinal, a última guardada é mostrada com a hora dela.
class FarmForecastRepository {
  FarmForecastRepository(this._dio, this._local, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final Dio _dio;
  final LocalData _local;
  final DateTime Function() _clock;

  Future<FarmForecast> forecast(int farmId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/weather/farms/$farmId/forecast',
      );
      final body = response.data ?? const <String, dynamic>{};
      final forecast = FarmForecast.fromJson(body);
      final days = body['days'];
      if (forecast.available && days is List && days.isNotEmpty) {
        await _local.saveForecast(
          farmId,
          forecast.fetchedAt ?? _clock(),
          jsonEncode(days),
        );
      }
      return forecast;
    } on DioException catch (e) {
      if (!isNetworkError(e)) rethrow;
      final stored = await _local.forecastOf(farmId);
      if (stored == null) rethrow;
      final days = (jsonDecode(stored.daysJson) as List)
          .whereType<Map<String, dynamic>>();
      return FarmForecast(
        available: true,
        fetchedAt: stored.fetchedAt,
        fromDevice: true,
        days: days.map(FarmForecastDay.fromJson).toList(),
      );
    }
  }
}

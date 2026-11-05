import 'package:dio/dio.dart';

import '../agenda/models.dart';
import 'operation_draft.dart';

enum ForecastAvailability { available, noForecast, unavailable }

class WeatherRiskItem {
  const WeatherRiskItem({required this.high, required this.message});
  final bool high;
  final String message;
}

/// Resposta de `GET /weather/operation-risk`. Só informa: nunca barra o
/// salvamento. `safe` só vale com previsão de fato (o servidor garante).
class WeatherRisk {
  const WeatherRisk({
    required this.availability,
    required this.safe,
    required this.risks,
    this.reason,
    this.forecast,
  });

  final ForecastAvailability availability;
  final bool safe;
  final String? reason;
  final List<WeatherRiskItem> risks;
  final WeatherForecast? forecast;

  factory WeatherRisk.fromJson(Map<String, dynamic> j) => WeatherRisk(
    availability: switch (j['availability']) {
      'AVAILABLE' => ForecastAvailability.available,
      'NO_FORECAST' => ForecastAvailability.noForecast,
      _ => ForecastAvailability.unavailable,
    },
    safe: j['safe'] == true,
    reason: j['reason'] as String?,
    risks: (j['risks'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((r) => WeatherRiskItem(
              high: r['level'] == 'HIGH',
              message: (r['message'] ?? '') as String,
            ))
        .toList(),
    forecast: j['forecast'] is Map<String, dynamic>
        ? WeatherForecast.fromJson(j['forecast'] as Map<String, dynamic>)
        : null,
  );
}

class WeatherForecast {
  const WeatherForecast({
    required this.windKmh,
    required this.rainMm,
    required this.humidityPercent,
    required this.minC,
    required this.maxC,
  });

  final double windKmh;
  final double rainMm;
  final double humidityPercent;
  final double minC;
  final double maxC;

  factory WeatherForecast.fromJson(Map<String, dynamic> j) {
    double n(String k) => (j[k] as num?)?.toDouble() ?? 0;
    return WeatherForecast(
      windKmh: n('windSpeedKmh'),
      rainMm: n('precipitationMm'),
      humidityPercent: n('humidityPercent'),
      minC: n('minTemperatureCelsius'),
      maxC: n('maxTemperatureCelsius'),
    );
  }
}

/// Chamadas de operação à API (as mesmas do `recursos.ts` do web). Não guarda
/// estado: quem chama atualiza a agenda depois.
class OperationsService {
  OperationsService(this._dio);

  final Dio _dio;

  /// Criação com `clientRequestId`: reenviar a mesma chave devolve 200 com a
  /// operação já criada, em vez de duplicar (contrato da branch
  /// `feat/backend-para-o-app`). Sem `cycleId`, o servidor usa o ciclo ativo.
  Future<Operation> create(OperationDraft draft, {required String clientRequestId}) async {
    final r = await _dio.post<dynamic>(
      '/operations',
      data: {...draft.toBody(), 'clientRequestId': clientRequestId},
    );
    return Operation.fromJson(r.data as Map<String, dynamic>);
  }

  Future<Operation> update(int id, OperationDraft draft) async {
    final r = await _dio.put<dynamic>('/operations/$id', data: draft.toBody());
    return Operation.fromJson(r.data as Map<String, dynamic>);
  }

  /// PATCH: muda só data e hora e preserva o resto (o PUT apagaria o que faltasse).
  Future<Operation> reschedule(int id, DateTime date, String hhmm) async {
    final r = await _dio.patch<dynamic>(
      '/operations/$id/reschedule',
      data: {'date': OperationDraft.dateParam(date), 'time': OperationDraft.timeParam(hhmm)},
    );
    return Operation.fromJson(r.data as Map<String, dynamic>);
  }

  Future<void> delete(int id) => _dio.delete<dynamic>('/operations/$id');

  Future<WeatherRisk> assessRisk({
    required int fieldId,
    required OperationType type,
    required DateTime date,
  }) async {
    final r = await _dio.get<dynamic>(
      '/weather/operation-risk',
      queryParameters: {'fieldId': fieldId, 'type': type.code, 'date': OperationDraft.dateParam(date)},
    );
    return WeatherRisk.fromJson(r.data as Map<String, dynamic>);
  }
}

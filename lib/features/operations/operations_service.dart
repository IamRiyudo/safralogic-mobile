import 'package:dio/dio.dart';

import '../../core/sync/engine/local_data.dart';
import '../../core/sync/engine/record_store.dart';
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

/// Operações: tudo grava no aparelho e sobe depois. A exceção é o risco do clima,
/// que depende da previsão atual. Não guarda estado.
class OperationsService {
  OperationsService(this._local, this._dio);

  final LocalData _local;
  final Dio _dio;

  /// Criação com `clientRequestId`: reenviar a mesma chave devolve a operação já
  /// criada, em vez de duplicar. Sem `cycleId`, o servidor usa o ciclo ativo.
  Future<Operation> create(OperationDraft draft, {required String clientRequestId}) async {
    final body = draft.toBody();
    final saved = await _local.create(
      'operations',
      parentId: draft.fieldId,
      data: {...body, 'status': 'PENDING'},
      request: SyncRequest(
        method: 'POST',
        path: '/operations',
        body: {...await _withRefs(body), 'clientRequestId': clientRequestId},
      ),
    );
    return Operation.fromJson(saved);
  }

  Future<void> update(int id, OperationDraft draft) async {
    final body = draft.toBody();
    await _local.update(
      'operations',
      id,
      data: {...?await _local.byId('operations', id), ...body},
      request: SyncRequest(
        method: 'PUT',
        path: '/operations/${await _local.refOf('operations', id)}',
        body: await _withRefs(body),
      ),
    );
  }

  /// PATCH: muda só data e hora e preserva o resto (o PUT apagaria o que faltasse).
  Future<void> reschedule(int id, DateTime date, String hhmm) async {
    final body = {'date': OperationDraft.dateParam(date), 'time': OperationDraft.timeParam(hhmm)};
    await _local.update(
      'operations',
      id,
      data: {...?await _local.byId('operations', id), ...body},
      request: SyncRequest(
        method: 'PATCH',
        path: '/operations/${await _local.refOf('operations', id)}/reschedule',
        body: body,
      ),
    );
  }

  Future<void> finalize(int id) => _changeStatus(id, 'finalize', 'COMPLETED');

  Future<void> reopen(int id) => _changeStatus(id, 'reopen', 'PENDING');

  Future<void> _changeStatus(int id, String action, String status) async {
    await _local.update(
      'operations',
      id,
      kind: action,
      data: {...?await _local.byId('operations', id), 'status': status},
      request: SyncRequest(
        method: 'PUT',
        path: '/operations/${await _local.refOf('operations', id)}/$action',
      ),
    );
  }

  Future<void> delete(int id) async {
    await _local.delete(
      'operations',
      id,
      request: SyncRequest(
        method: 'DELETE',
        path: '/operations/${await _local.refOf('operations', id)}',
      ),
    );
  }

  /// Talhão e safra podem ter nascido no aparelho e ainda não ter id do servidor.
  Future<Map<String, dynamic>> _withRefs(Map<String, dynamic> body) async {
    final cycleId = body['cycleId'] as int?;
    return {
      ...body,
      'fieldId': await _local.refOf('fields', body['fieldId'] as int),
      if (cycleId != null) 'cycleId': await _local.refOf('cycles', cycleId),
    };
  }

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

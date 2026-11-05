import 'dart:convert';

import 'package:dio/dio.dart';

import '../../core/format.dart';
import '../../core/sync/engine/local_data.dart';
import '../../core/sync/engine/record_store.dart';
import '../agenda/models.dart';
import 'operation_draft.dart';
import 'weather/daily_forecast.dart';
import 'weather/operation_weather_risk_analyzer.dart';

enum ForecastAvailability { available, noForecast, unavailable }

/// Risco climático de uma operação, calculado no aparelho com a previsão guardada.
/// Só informa: nunca barra o salvamento. `safe` só vale com previsão de fato.
/// [fetchedAt] é quando essa previsão foi baixada.
class WeatherRisk {
  const WeatherRisk({
    required this.availability,
    required this.safe,
    required this.risks,
    this.reason,
    this.forecast,
    this.fetchedAt,
  });

  final ForecastAvailability availability;
  final bool safe;
  final String? reason;
  final List<WeatherRiskItem> risks;
  final WeatherForecast? forecast;
  final DateTime? fetchedAt;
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
}

/// Operações: tudo grava no aparelho e sobe depois. O risco do clima também fica no
/// aparelho: usa a previsão da fazenda baixada quando havia sinal. Não guarda estado.
class OperationsService {
  OperationsService(this._local, this._dio, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final LocalData _local;
  final Dio _dio;
  final DateTime Function() _clock;

  /// Previsão guardada há menos que isso não é baixada de novo: o painel recalcula
  /// a cada troca de talhão, tipo ou data, e o provedor não precisa de tanto.
  static const _forecastFreshness = Duration(hours: 3);
  static const _forecastTimeout = Duration(seconds: 6);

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

  /// Risco climático da operação. Com sinal, atualiza a previsão da fazenda no
  /// aparelho; o cálculo é sempre feito aqui, com o que está guardado, pela mesma
  /// regra do servidor. Sem previsão guardada, diz isso, nunca "sem risco".
  Future<WeatherRisk> assessRisk({
    required int fieldId,
    required OperationType type,
    required DateTime date,
  }) async {
    final field = await _local.byId('fields', fieldId);
    final farmId = field?['farmId'] as int?;
    if (farmId == null) {
      return const WeatherRisk(
        availability: ForecastAvailability.unavailable,
        safe: false,
        risks: [],
        reason: 'Talhão não encontrado neste aparelho.',
      );
    }

    await _refreshForecast(farmId);
    final stored = await _local.forecastOf(farmId);
    if (stored == null) {
      return const WeatherRisk(
        availability: ForecastAvailability.unavailable,
        safe: false,
        risks: [],
        reason: 'Sem previsão guardada neste aparelho. Ela é baixada quando houver sinal; você pode salvar mesmo assim.',
      );
    }

    final days = (jsonDecode(stored.daysJson) as List)
        .whereType<Map<String, dynamic>>()
        .map(DailyForecast.fromJson)
        .toList();
    final day = days.where((d) => dateOnly(d.date) == dateOnly(date)).firstOrNull;
    if (day == null) {
      return WeatherRisk(
        availability: ForecastAvailability.noForecast,
        safe: false,
        risks: const [],
        reason: 'Sem previsão guardada para ${formatDate(date)}. '
            'A última, de ${formatDateTime(stored.fetchedAt)}, cobre outras datas.',
        fetchedAt: stored.fetchedAt,
      );
    }

    final risks = analyzeOperationWeather(type, day);
    return WeatherRisk(
      availability: ForecastAvailability.available,
      safe: risks.isEmpty,
      risks: risks,
      fetchedAt: stored.fetchedAt,
      forecast: WeatherForecast(
        windKmh: day.windKmh,
        rainMm: day.rainMm,
        humidityPercent: day.humidityPercent,
        minC: day.minC,
        maxC: day.maxC,
      ),
    );
  }

  /// Baixa a previsão da fazenda quando a guardada está velha ou não existe.
  /// Qualquer falha (sem sinal, servidor fora, fazenda ainda só no aparelho) deixa
  /// a previsão antiga como está.
  Future<void> _refreshForecast(int farmId) async {
    if (farmId <= 0) return;
    final stored = await _local.forecastOf(farmId);
    if (stored != null && _clock().difference(stored.fetchedAt) < _forecastFreshness) return;
    try {
      final r = await _dio.get<dynamic>('/weather/farms/$farmId/forecast').timeout(_forecastTimeout);
      final body = r.data;
      if (body is! Map<String, dynamic> || body['availability'] != 'AVAILABLE') return;
      final days = body['days'];
      if (days is! List || days.isEmpty) return;
      await _local.saveForecast(farmId, _clock(), jsonEncode(days));
    } catch (_) {
      // Sem sinal ou servidor fora: segue com o que está guardado.
    }
  }
}

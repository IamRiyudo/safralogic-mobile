import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/operations/operations_service.dart';

import 'support/fake_backend.dart';
import 'support/local_support.dart';

Map<String, Object?> _day(String date, {double wind = 5, double rain = 0, double humidity = 70}) => {
  'date': date,
  'windSpeedKmh': wind,
  'precipitationMm': rain,
  'precipitationProbabilityPercent': 10,
  'humidityPercent': humidity,
  'maxTemperatureCelsius': 31.0,
  'minTemperatureCelsius': 19.0,
};

Map<String, Object?> _forecast({List<Map<String, Object?>>? days}) => {
  'farmId': 1,
  'availability': 'AVAILABLE',
  'fetchedAt': '2026-11-05T18:07:00Z',
  'reason': null,
  'days': days ?? [_day('2026-11-20', wind: 18), _day('2026-11-21')],
};

void main() {
  late FakeBackend backend;
  late TestLocal local;
  late OperationsService service;
  var now = DateTime(2026, 11, 5, 15, 7);

  Future<void> setUpWith(FakeHandler handler) async {
    backend = FakeBackend(handler);
    final dio = Dio(BaseOptions(baseUrl: 'http://teste'))..httpClientAdapter = backend;
    local = TestLocal();
    addTearDown(local.close);
    await local.seed('fields', {'id': 7, 'farmId': 1, 'identification': 'Talhão 7'});
    service = OperationsService(local.data, dio, clock: () => now);
  }

  setUp(() => now = DateTime(2026, 11, 5, 15, 7));

  test('com sinal baixa a previsão da fazenda, guarda e calcula o risco com ela', () async {
    await setUpWith((r) => FakeReply(200, _forecast()));

    final risk = await service.assessRisk(fieldId: 7, type: OperationType.spraying, date: DateTime(2026, 11, 20));

    expect(backend.requests.single.path, '/weather/farms/1/forecast');
    expect(risk.availability, ForecastAvailability.available);
    expect(risk.risks.map((r) => r.message), contains('Vento de 18 km/h inadequado (deriva).'));
    expect(risk.fetchedAt, isNotNull);
    expect(await local.data.forecastOf(1), isNotNull);
  });

  test('sem sinal usa a previsão guardada e diz de quando ela é', () async {
    await setUpWith((r) => FakeReply(200, _forecast()));
    await service.assessRisk(fieldId: 7, type: OperationType.spraying, date: DateTime(2026, 11, 20));

    backend.handler = (r) => throw StateError('offline');
    now = DateTime(2026, 11, 5, 19, 0);
    final risk = await service.assessRisk(fieldId: 7, type: OperationType.spraying, date: DateTime(2026, 11, 20));

    expect(risk.availability, ForecastAvailability.available);
    expect(risk.risks, isNotEmpty);
    expect(risk.fetchedAt, DateTime(2026, 11, 5, 15, 7));
  });

  test('previsão guardada há menos de 3 horas não é baixada de novo', () async {
    await setUpWith((r) => FakeReply(200, _forecast()));
    await service.assessRisk(fieldId: 7, type: OperationType.spraying, date: DateTime(2026, 11, 20));
    now = DateTime(2026, 11, 5, 17, 0);
    await service.assessRisk(fieldId: 7, type: OperationType.harvesting, date: DateTime(2026, 11, 21));

    expect(backend.requests, hasLength(1));
  });

  test('sem sinal e sem previsão guardada: texto claro, e nunca "sem risco"', () async {
    await setUpWith((r) => throw StateError('offline'));

    final risk = await service.assessRisk(fieldId: 7, type: OperationType.spraying, date: DateTime(2026, 11, 20));

    expect(risk.availability, ForecastAvailability.unavailable);
    expect(risk.safe, isFalse);
    expect(risk.reason, contains('Sem previsão guardada'));
  });

  test('data fora dos dias guardados: sem previsão para a data, com a data no formato do app', () async {
    await setUpWith((r) => FakeReply(200, _forecast()));

    final risk = await service.assessRisk(fieldId: 7, type: OperationType.spraying, date: DateTime(2026, 12, 30));

    expect(risk.availability, ForecastAvailability.noForecast);
    expect(risk.safe, isFalse);
    expect(risk.reason, contains('30/12/2026'));
  });

  test('servidor respondendo UNAVAILABLE não apaga a previsão que já estava guardada', () async {
    await setUpWith((r) => FakeReply(200, _forecast()));
    await service.assessRisk(fieldId: 7, type: OperationType.spraying, date: DateTime(2026, 11, 20));

    now = DateTime(2026, 11, 6, 9, 0);
    backend.handler = (r) => FakeReply(200, {'farmId': 1, 'availability': 'UNAVAILABLE', 'reason': 'x', 'days': []});
    final risk = await service.assessRisk(fieldId: 7, type: OperationType.spraying, date: DateTime(2026, 11, 20));

    expect(risk.availability, ForecastAvailability.available);
    expect(jsonDecode((await local.data.forecastOf(1))!.daysJson), isNotEmpty);
  });
}

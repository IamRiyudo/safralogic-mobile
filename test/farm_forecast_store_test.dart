import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/sync/engine/weather_local_store.dart';
import 'package:safralogic_mobile/features/farms/weather/farm_forecast_repository.dart';

import 'support/fake_backend.dart';
import 'support/local_support.dart';

/// Só os dois métodos que o clima usa: prova que o repositório não pede o LocalData inteiro.
class _MemoryStore implements WeatherLocalStore {
  final saved = <int, ({DateTime fetchedAt, String daysJson})>{};

  @override
  Future<void> saveForecast(int farmId, DateTime fetchedAt, String daysJson) async {
    saved[farmId] = (fetchedAt: fetchedAt, daysJson: daysJson);
  }

  @override
  Future<({DateTime fetchedAt, String daysJson})?> forecastOf(int farmId) async => saved[farmId];
}

Map<String, Object?> _day(String date) => {
  'date': date,
  'windSpeedKmh': 10.4,
  'precipitationMm': 12.5,
  'precipitationProbabilityPercent': 80,
  'humidityPercent': 70,
  'maxTemperatureCelsius': 29.2,
  'minTemperatureCelsius': 18,
};

void main() {
  Dio dioWith(FakeHandler handler) =>
      Dio(BaseOptions(baseUrl: 'http://teste'))..httpClientAdapter = FakeBackend(handler);

  test('com sinal guarda os dias na loja estreita; sem sinal devolve a guardada', () async {
    final store = _MemoryStore();
    final online = FarmForecastRepository(
      dioWith((r) => FakeReply(200, {'availability': 'AVAILABLE', 'fetchedAt': '2026-11-27T09:30:00', 'days': [_day('2026-11-27')]})),
      store,
      clock: () => DateTime(2026, 11, 27, 9, 30),
    );
    final fresh = await online.forecast(3);
    expect(fresh.fromDevice, isFalse);
    expect(store.saved[3]!.fetchedAt, DateTime(2026, 11, 27, 9, 30));

    final offline = FarmForecastRepository(
      dioWith((r) => throw StateError('offline')),
      store,
    );
    final stored = await offline.forecast(3);
    expect(stored.fromDevice, isTrue);
    expect(stored.days, hasLength(1));
  });

  test('o LocalData do aparelho cumpre o mesmo papel (a mesma loja estreita)', () async {
    final local = TestLocal();
    addTearDown(local.close);
    final WeatherLocalStore store = local.data;
    await store.saveForecast(3, DateTime(2026, 11, 27, 9, 30), '[]');
    expect((await store.forecastOf(3))!.daysJson, '[]');
  });
}

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/farms/weather/farm_forecast_controller.dart';
import 'package:safralogic_mobile/features/farms/weather/farm_forecast_repository.dart';

import 'support/fake_backend.dart';
import 'support/local_support.dart';

Map<String, Object?> _day(String date) => {
  'date': date,
  'windSpeedKmh': 10.4,
  'precipitationMm': 12.5,
  'precipitationProbabilityPercent': 80,
  'humidityPercent': 70,
  'maxTemperatureCelsius': 29.2,
  'minTemperatureCelsius': 18,
};

Map<String, Object?> _body({
  String availability = 'AVAILABLE',
  List<Map<String, Object?>>? days,
  String? reason,
}) => {
  'farmId': 3,
  'availability': availability,
  'fetchedAt': '2026-11-27T09:30:00',
  'reason': reason,
  'days': days ?? [_day('2026-11-27'), _day('2026-11-28')],
};

void main() {
  late FakeBackend backend;
  late TestLocal local;
  late FarmForecastController controller;

  Future<void> setUpWith(FakeHandler handler) async {
    backend = FakeBackend(handler);
    final dio = Dio(BaseOptions(baseUrl: 'http://teste'))
      ..httpClientAdapter = backend;
    local = TestLocal();
    addTearDown(local.close);
    controller = FarmForecastController(
      FarmForecastRepository(dio, local.data, clock: () => DateTime(2026, 11, 27, 9, 30)),
      farmId: 3,
    );
    addTearDown(controller.dispose);
  }

  test('começa carregando e termina com os dias da fazenda', () async {
    await setUpWith((r) => FakeReply(200, _body()));
    expect(controller.state, FarmForecastState.loading);

    await controller.load();

    expect(backend.requests.single.path, '/weather/farms/3/forecast');
    expect(controller.state, FarmForecastState.ready);
    expect(controller.forecast!.days, hasLength(2));
    expect(controller.forecast!.fromDevice, isFalse);
  });

  test('guarda a previsão disponível no aparelho', () async {
    await setUpWith((r) => FakeReply(200, _body()));
    await controller.load();
    expect(await local.data.forecastOf(3), isNotNull);
  });

  test(
    'provedor sem previsão vira indisponível com o motivo, sem guardar',
    () async {
      await setUpWith(
        (r) => FakeReply(
          200,
          _body(
            availability: 'UNAVAILABLE',
            days: [],
            reason: 'O provedor não respondeu.',
          ),
        ),
      );
      await controller.load();
      expect(controller.state, FarmForecastState.unavailable);
      expect(controller.forecast!.reason, 'O provedor não respondeu.');
      expect(await local.data.forecastOf(3), isNull);
    },
  );

  test('disponível sem nenhum dia vira o estado vazio', () async {
    await setUpWith((r) => FakeReply(200, _body(days: [])));
    await controller.load();
    expect(controller.state, FarmForecastState.noDays);
  });

  test(
    'sem sinal e com cópia guardada mostra a última, marcada como do aparelho',
    () async {
      await setUpWith((r) => FakeReply(200, _body()));
      await controller.load();

      backend.handler = (r) => throw StateError('offline');
      await controller.load();

      expect(controller.state, FarmForecastState.ready);
      expect(controller.forecast!.fromDevice, isTrue);
      expect(controller.forecast!.fetchedText, 'Atualizado às 09:30');
    },
  );

  test(
    'sem sinal e sem nada guardado vira offline, não erro de servidor',
    () async {
      await setUpWith((r) => throw StateError('offline'));
      await controller.load();
      expect(controller.state, FarmForecastState.offline);
      expect(controller.forecast, isNull);
    },
  );

  test('erro do servidor sem cópia vira falha', () async {
    await setUpWith((r) => FakeReply(500, {'message': 'quebrou'}));
    await controller.load();
    expect(controller.state, FarmForecastState.failed);
  });

  test(
    'Tentar de novo refaz a busca e a resposta nova substitui a falha',
    () async {
      await setUpWith((r) => FakeReply(500, {'message': 'quebrou'}));
      await controller.load();
      backend.handler = (r) => FakeReply(200, _body());
      await controller.load();
      expect(controller.state, FarmForecastState.ready);
      expect(backend.requests, hasLength(2));
    },
  );

  test('provedor indisponível não apaga a cópia guardada', () async {
    await setUpWith((r) => FakeReply(200, _body()));
    await controller.load();

    backend.handler = (r) => FakeReply(200, _body(availability: 'UNAVAILABLE', days: [], reason: 'fora'));
    await controller.load();
    expect(controller.state, FarmForecastState.unavailable);

    backend.handler = (r) => throw StateError('offline');
    await controller.load();
    expect(controller.state, FarmForecastState.ready);
    expect(controller.forecast!.fromDevice, isTrue);
  });
}

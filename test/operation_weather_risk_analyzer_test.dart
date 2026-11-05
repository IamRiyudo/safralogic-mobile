import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/operations/weather/daily_forecast.dart';
import 'package:safralogic_mobile/features/operations/weather/operation_weather_risk_analyzer.dart';

/// Os mesmos casos de `OperationWeatherRiskAnalyzerTest` do backend (módulo
/// weather). Mudou lá, muda aqui: é isso que mantém a regra do aparelho igual à
/// do servidor.
DailyForecast day(double wind, double rain, double humidity) => DailyForecast(
  date: DateTime(2026, 11, 20),
  windKmh: wind,
  rainMm: rain,
  precipitationProbabilityPercent: 0,
  humidityPercent: humidity,
  maxC: 30,
  minC: 18,
);

List<(bool, String)> run(OperationType type, DailyForecast f) =>
    analyzeOperationWeather(type, f).map((r) => (r.high, r.message)).toList();

void main() {
  test('pulverização com vento, chuva e umidade baixa: três riscos', () {
    expect(run(OperationType.spraying, day(18.2, 2.5, 43)), [
      (true, 'Vento de 18 km/h inadequado (deriva).'),
      (true, 'Chuva prevista de 2,5 mm (lavagem do produto).'),
      (false, 'Umidade baixa (43%). Risco de evaporação.'),
    ]);
  });

  test('pulverização no limite (vento 10, umidade 50, chuva 0.09): sem risco', () {
    expect(run(OperationType.spraying, day(10.0, 0.09, 50.0)), isEmpty);
  });

  test('chuva de 0,1 mm já conta na pulverização', () {
    expect(run(OperationType.spraying, day(5, 0.1, 70)), [
      (true, 'Chuva prevista de 0,1 mm (lavagem do produto).'),
    ]);
  });

  test('colheita com chuva: risco alto', () {
    expect(run(OperationType.harvesting, day(30, 0.1, 20)), [
      (true, 'Chuva prevista de 0,1 mm impede a colheita (umidade do grão).'),
    ]);
  });

  test('colheita sem chuva ignora vento e umidade', () {
    expect(run(OperationType.harvesting, day(30, 0.0, 20)), isEmpty);
  });

  test('plantio: 9.9 mm não alerta, 10 mm alerta como médio', () {
    expect(run(OperationType.planting, day(0, 9.9, 80)), isEmpty);
    expect(run(OperationType.planting, day(0, 10.0, 80)), [
      (false, 'Chuva forte de 10,0 mm. Solo pode estar encharcado.'),
    ]);
  });

  test('adubação, calagem e outro não têm regra', () {
    final bad = day(40, 50, 10);
    expect(run(OperationType.fertilizing, bad), isEmpty);
    expect(run(OperationType.liming, bad), isEmpty);
    expect(run(OperationType.other, bad), isEmpty);
  });
}

import '../../agenda/models.dart';
import 'daily_forecast.dart';

/// Regras agronômicas de risco por tipo de operação. Porta de
/// `OperationWeatherRiskAnalyzer` (backend, módulo weather): mesmos limiares, mesmas
/// frases. Os casos de `OperationWeatherRiskAnalyzerTest` rodam também aqui
/// (`test/operation_weather_risk_analyzer_test.dart`).
///
/// Adubação, calagem e "outro" não têm regra, como no servidor.

/// Acima disso a deriva leva o produto para fora do alvo.
const _maxSprayingWindKmh = 10.0;

/// Abaixo disso a gota evapora antes de atingir a folha.
const _minSprayingHumidityPercent = 50.0;

/// Qualquer chuva no dia já compromete aplicação e colheita.
const _rainThresholdMm = 0.1;

/// Volume que encharca o solo a ponto de atrapalhar o plantio.
const _heavyRainThresholdMm = 10.0;

/// Vírgula decimal, como o servidor formata em pt-BR.
String _n(double v, int digits) => v.toStringAsFixed(digits).replaceAll('.', ',');

List<WeatherRiskItem> analyzeOperationWeather(OperationType type, DailyForecast f) {
  final risks = <WeatherRiskItem>[];
  final raining = f.rainMm >= _rainThresholdMm;

  switch (type) {
    case OperationType.spraying:
      if (f.windKmh > _maxSprayingWindKmh) {
        risks.add(WeatherRiskItem(high: true, message: 'Vento de ${_n(f.windKmh, 0)} km/h inadequado (deriva).'));
      }
      if (raining) {
        risks.add(WeatherRiskItem(high: true, message: 'Chuva prevista de ${_n(f.rainMm, 1)} mm (lavagem do produto).'));
      }
      if (f.humidityPercent < _minSprayingHumidityPercent) {
        risks.add(WeatherRiskItem(high: false, message: 'Umidade baixa (${_n(f.humidityPercent, 0)}%). Risco de evaporação.'));
      }
    case OperationType.harvesting:
      if (raining) {
        risks.add(WeatherRiskItem(
          high: true,
          message: 'Chuva prevista de ${_n(f.rainMm, 1)} mm impede a colheita (umidade do grão).',
        ));
      }
    case OperationType.planting:
      if (f.rainMm >= _heavyRainThresholdMm) {
        risks.add(WeatherRiskItem(high: false, message: 'Chuva forte de ${_n(f.rainMm, 1)} mm. Solo pode estar encharcado.'));
      }
    case OperationType.fertilizing || OperationType.liming || OperationType.other:
      break;
  }
  return List.unmodifiable(risks);
}

import '../../farms/weather/farm_forecast_models.dart';

/// Previsão de um dia, como a rota `GET /weather/farms/{farmId}/forecast` entrega
/// e como fica guardada no aparelho. Mesmas unidades do servidor: vento em km/h,
/// chuva em mm, umidade e probabilidade em %.
class DailyForecast {
  const DailyForecast({
    required this.date,
    required this.windKmh,
    required this.rainMm,
    required this.precipitationProbabilityPercent,
    required this.humidityPercent,
    required this.maxC,
    required this.minC,
  });

  final DateTime date;
  final double windKmh;
  final double rainMm;
  final int precipitationProbabilityPercent;
  final double humidityPercent;
  final double maxC;
  final double minC;

  /// Lê o mesmo JSON do card da fazenda ([FarmForecastDay]); aqui a medida que faltou
  /// vale zero, porque a regra de risco precisa de número.
  factory DailyForecast.fromJson(Map<String, dynamic> j) {
    final d = FarmForecastDay.fromJson(j);
    return DailyForecast(
      date: d.date,
      windKmh: d.windKmh ?? 0,
      rainMm: d.rainMm ?? 0,
      precipitationProbabilityPercent: d.rainProbabilityPercent?.toInt() ?? 0,
      humidityPercent: d.humidityPercent ?? 0,
      maxC: d.maxC ?? 0,
      minC: d.minC ?? 0,
    );
  }
}

/// Um risco achado pela regra: alto ou médio, com a frase que a tela mostra.
class WeatherRiskItem {
  const WeatherRiskItem({required this.high, required this.message});
  final bool high;
  final String message;
}

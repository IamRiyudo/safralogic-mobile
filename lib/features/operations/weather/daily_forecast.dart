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

  factory DailyForecast.fromJson(Map<String, dynamic> j) {
    double n(String k) => (j[k] as num?)?.toDouble() ?? 0;
    final parts = (j['date'] as String).split('-').map(int.parse).toList();
    return DailyForecast(
      date: DateTime(parts[0], parts[1], parts[2]),
      windKmh: n('windSpeedKmh'),
      rainMm: n('precipitationMm'),
      precipitationProbabilityPercent: (j['precipitationProbabilityPercent'] as num?)?.toInt() ?? 0,
      humidityPercent: n('humidityPercent'),
      maxC: n('maxTemperatureCelsius'),
      minC: n('minTemperatureCelsius'),
    );
  }
}

/// Um risco achado pela regra: alto ou médio, com a frase que a tela mostra.
class WeatherRiskItem {
  const WeatherRiskItem({required this.high, required this.message});
  final bool high;
  final String message;
}

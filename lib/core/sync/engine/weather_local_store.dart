/// O que o clima precisa do aparelho: guardar a previsão da fazenda e ler a última.
/// O [LocalData] cumpre este papel; quem só lida com a previsão depende só destes dois.
abstract interface class WeatherLocalStore {
  /// Guarda a previsão da fazenda, no lugar da anterior.
  Future<void> saveForecast(int farmId, DateTime fetchedAt, String daysJson);

  /// A última previsão guardada da fazenda, ou nada se nunca foi baixada.
  Future<({DateTime fetchedAt, String daysJson})?> forecastOf(int farmId);
}

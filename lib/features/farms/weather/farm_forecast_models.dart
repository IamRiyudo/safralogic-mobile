import '../../../core/format.dart';

/// A partir do 8º dia a previsão perde precisão (o provedor cobre 16 dias).
const firstLessReliableDay = 7;

const _weekdays = ['seg.', 'ter.', 'qua.', 'qui.', 'sex.', 'sáb.', 'dom.'];

String _two(int n) => n.toString().padLeft(2, '0');

/// Medida com no máximo uma casa e vírgula decimal (`formatarMedida` do web);
/// sem dado vira traço, nunca zero.
String _measure(num? value, [String unit = '']) {
  if (value == null) return '—';
  final text = formatFixed(value, 1).replaceFirst(RegExp(r',0$'), '');
  return '$text$unit';
}

/// Um dia da previsão da fazenda (`DiaPrevisao` do web). Toda medida pode faltar.
class FarmForecastDay {
  const FarmForecastDay({
    required this.date,
    this.windKmh,
    this.rainMm,
    this.rainProbabilityPercent,
    this.humidityPercent,
    this.maxC,
    this.minC,
  });

  final DateTime date;
  final double? windKmh;
  final double? rainMm;
  final double? rainProbabilityPercent;
  final double? humidityPercent;
  final double? maxC;
  final double? minC;

  factory FarmForecastDay.fromJson(Map<String, dynamic> json) {
    double? n(String key) => (json[key] as num?)?.toDouble();
    final parts = (json['date'] as String).split('-').map(int.parse).toList();
    return FarmForecastDay(
      date: DateTime(parts[0], parts[1], parts[2]),
      windKmh: n('windSpeedKmh'),
      rainMm: n('precipitationMm'),
      rainProbabilityPercent: n('precipitationProbabilityPercent'),
      humidityPercent: n('humidityPercent'),
      maxC: n('maxTemperatureCelsius'),
      minC: n('minTemperatureCelsius'),
    );
  }

  /// "sex., 27/11"
  String get dayLabel =>
      '${_weekdays[date.weekday - 1]}, ${_two(date.day)}/${_two(date.month)}';

  /// "12,5 mm, 80%"
  String get rainText =>
      '${_measure(rainMm, ' mm')}, ${_measure(rainProbabilityPercent, '%')}';

  /// "18 / 29,2 °C"
  String get temperatureText => '${_measure(minC)} / ${_measure(maxC)} °C';

  /// "10,4 km/h"
  String get windText => _measure(windKmh, ' km/h');

  /// "70%"
  String get humidityText => _measure(humidityPercent, '%');
}

/// A previsão de 16 dias da fazenda (`PrevisaoFazenda` do web).
class FarmForecast {
  const FarmForecast({
    required this.available,
    required this.days,
    this.fetchedAt,
    this.reason,
    this.fromDevice = false,
  });

  final bool available;
  final List<FarmForecastDay> days;
  final DateTime? fetchedAt;
  final String? reason;

  /// Veio da cópia guardada no aparelho, porque o servidor não respondeu.
  final bool fromDevice;

  factory FarmForecast.fromJson(Map<String, dynamic> json) {
    final fetched = json['fetchedAt'] as String?;
    final rawDays = json['days'];
    return FarmForecast(
      available: json['availability'] == 'AVAILABLE',
      fetchedAt: fetched == null ? null : DateTime.tryParse(fetched)?.toLocal(),
      reason: json['reason'] as String?,
      days: rawDays is List
          ? rawDays
                .whereType<Map<String, dynamic>>()
                .map(FarmForecastDay.fromJson)
                .toList()
          : const [],
    );
  }

  /// "Atualizado às 09:30"; nada quando o provedor não deu previsão.
  String? get fetchedText {
    final at = fetchedAt;
    if (!available || at == null) return null;
    return 'Atualizado às ${_two(at.hour)}:${_two(at.minute)}';
  }

  List<FarmForecastDay> get reliableDays =>
      days.take(firstLessReliableDay).toList();

  List<FarmForecastDay> get lessReliableDays =>
      days.skip(firstLessReliableDay).toList();
}

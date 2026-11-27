import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/farms/weather/farm_forecast_models.dart';

Map<String, dynamic> _day(
  String date, {
  Object? wind = 10.4,
  Object? mm = 12.5,
  Object? pct = 80,
}) => {
  'date': date,
  'windSpeedKmh': wind,
  'precipitationMm': mm,
  'precipitationProbabilityPercent': pct,
  'humidityPercent': 70,
  'maxTemperatureCelsius': 29.2,
  'minTemperatureCelsius': 18,
};

void main() {
  group('FarmForecastDay', () {
    test(
      'escreve o dia, a chuva, a temperatura, o vento e a umidade como o web',
      () {
        final day = FarmForecastDay.fromJson(_day('2026-11-27'));
        expect(day.dayLabel, 'sex., 27/11');
        expect(day.rainText, '12,5 mm, 80%');
        expect(day.temperatureText, '18 / 29,2 °C');
        expect(day.windText, '10,4 km/h');
        expect(day.humidityText, '70%');
      },
    );

    test('medida que o provedor não mandou vira traço, nunca zero', () {
      final day = FarmForecastDay.fromJson(
        _day('2026-11-30', wind: null, mm: null, pct: null),
      );
      expect(day.windText, '—');
      expect(day.rainText, '—, —');
      expect(day.temperatureText, '18 / 29,2 °C');
    });

    test('os sete dias da semana abreviam em português', () {
      const expected = ['seg.', 'ter.', 'qua.', 'qui.', 'sex.', 'sáb.', 'dom.'];
      for (var i = 0; i < 7; i++) {
        final day = FarmForecastDay.fromJson(_day('2026-11-${23 + i}'));
        expect(day.dayLabel.split(',').first, expected[i]);
      }
    });

    test('uma casa decimal no máximo e vírgula decimal', () {
      final day = FarmForecastDay.fromJson(
        _day('2026-11-27', wind: 10.46, mm: 0),
      );
      expect(day.windText, '10,5 km/h');
      expect(day.rainText, '0 mm, 80%');
    });
  });

  group('FarmForecast', () {
    test('disponível lê os dias e a hora da busca', () {
      final f = FarmForecast.fromJson({
        'farmId': 3,
        'availability': 'AVAILABLE',
        'fetchedAt': '2026-11-27T09:30:00',
        'reason': null,
        'days': [_day('2026-11-27')],
      });
      expect(f.available, isTrue);
      expect(f.days, hasLength(1));
      expect(f.fetchedText, 'Atualizado às 09:30');
    });

    test('indisponível guarda o motivo e não tem dias', () {
      final f = FarmForecast.fromJson({
        'farmId': 3,
        'availability': 'UNAVAILABLE',
        'fetchedAt': null,
        'reason': 'O provedor não respondeu.',
        'days': <dynamic>[],
      });
      expect(f.available, isFalse);
      expect(f.reason, 'O provedor não respondeu.');
      expect(f.fetchedText, isNull);
    });

    test('os 7 primeiros dias são confiáveis e do 8º ao 16º não', () {
      final days = [
        for (var i = 0; i < 16; i++)
          _day('2026-11-${(i + 1).toString().padLeft(2, '0')}'),
      ];
      final f = FarmForecast.fromJson({
        'availability': 'AVAILABLE',
        'fetchedAt': '2026-11-01T08:00:00',
        'days': days,
      });
      expect(f.reliableDays, hasLength(7));
      expect(f.lessReliableDays, hasLength(9));
    });
  });
}

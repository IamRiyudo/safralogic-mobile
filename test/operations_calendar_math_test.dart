import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/operations/calendar_math.dart';

void main() {
  group('monthCells', () {
    test('fevereiro de 2026 (28 dias, começa no domingo) tem 4 semanas cheias', () {
      final cells = monthCells(DateTime(2026, 2));
      expect(cells.length, 28);
      expect(cells.first, DateTime(2026, 2, 1));
      expect(cells.last, DateTime(2026, 2, 28));
      expect(cells.whereType<DateTime>().length, 28);
    });

    test('fevereiro de 2028 tem 29 dias, 30 dias e 31 dias fecham em múltiplos de 7', () {
      expect(monthCells(DateTime(2028, 2)).whereType<DateTime>().length, 29);
      expect(monthCells(DateTime(2026, 11)).whereType<DateTime>().length, 30);
      expect(monthCells(DateTime(2026, 12)).whereType<DateTime>().length, 31);
      for (final m in List.generate(24, (i) => DateTime(2026, 1 + i))) {
        expect(monthCells(m).length % 7, 0, reason: '$m');
        expect(monthCells(m).length, lessThanOrEqualTo(42));
      }
    });

    test('a semana começa no domingo: 1º de novembro de 2026 (domingo) não tem vazio antes', () {
      final cells = monthCells(DateTime(2026, 11));
      expect(cells.first, DateTime(2026, 11, 1));
      // 1º de dezembro de 2026 é terça: duas células vazias antes.
      final dec = monthCells(DateTime(2026, 12));
      expect(dec.take(2), [null, null]);
      expect(dec[2], DateTime(2026, 12, 1));
    });
  });

  test('weekOf devolve domingo a sábado, mesmo atravessando o mês', () {
    final week = weekOf(DateTime(2026, 12, 2));
    expect(week.first, DateTime(2026, 11, 29));
    expect(week.last, DateTime(2026, 12, 5));
    expect(week.length, 7);
  });

  test('addMonths vira o ano e monthTitle escreve o mês por extenso', () {
    expect(addMonths(DateTime(2026, 12), 1), DateTime(2027, 1));
    expect(addMonths(DateTime(2026, 1), -1), DateTime(2025, 12));
    expect(monthTitle(DateTime(2026, 11)), 'Novembro de 2026');
  });

  test('textos de dia e contagem', () {
    final today = DateTime(2026, 11, 5);
    expect(selectedDayTitle(today, today), 'Hoje, 5 de novembro');
    expect(selectedDayTitle(DateTime(2026, 11, 6), today), 'Sexta-feira, 6 de novembro');
    expect(operationCountText(1), '1 operação');
    expect(operationCountText(3), '3 operações');
  });
}

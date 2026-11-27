import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/cycles/cycle_models.dart';
import 'package:safralogic_mobile/features/field/vigor/vigor_season.dart';

Cycle _c(int id, String start, {String? end, bool active = false}) => Cycle(
  id: id,
  fieldId: 1,
  name: 'Safra $id',
  startDate: DateTime.parse(start),
  endDate: end == null ? null : DateTime.parse(end),
  active: active,
);

void main() {
  final cycles = [
    _c(3, '2025-09-20', end: '2026-03-10'),
    _c(2, '2026-09-20', active: true),
    _c(1, '2024-09-20', end: '2025-03-10'),
  ];

  test('escolhe a safra em andamento', () {
    expect(chooseSeason(cycles)!.id, 2);
  });

  test('sem safra em andamento, a mais recente', () {
    expect(
      chooseSeason([
        _c(1, '2024-09-20', end: '2025-03-10'),
        _c(3, '2025-09-20', end: '2026-03-10'),
      ])!.id,
      3,
    );
  });

  test('sem safra nenhuma, nada', () {
    expect(chooseSeason(const []), isNull);
  });

  test('a anterior é a de início mais próximo antes da escolhida', () {
    expect(previousSeason(cycles, cycles[1])!.id, 3);
    expect(previousSeason(cycles, cycles[2]), isNull);
  });

  test('período: do início da safra ao fim, ou hoje se em andamento', () {
    final p = seasonPeriod(cycles[1], today: DateTime(2026, 11, 27));
    expect(p.from, '2026-09-20');
    expect(p.to, '2026-11-27');
    final fechada = seasonPeriod(cycles[0], today: DateTime(2026, 11, 27));
    expect(fechada.to, '2026-03-10');
  });

  test(
    'o servidor recusa mais de 366 dias: a janela começa 366 dias antes do fim',
    () {
      final p = seasonPeriod(
        _c(9, '2024-01-01', active: true),
        today: DateTime(2026, 11, 27),
      );
      expect(p.to, '2026-11-27');
      expect(p.from, '2025-11-26');
    },
  );
}

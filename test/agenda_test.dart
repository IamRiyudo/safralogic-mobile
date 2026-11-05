import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/format.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';

void main() {
  test('lê uma operação como o backend devolve', () {
    final op = Operation.fromJson({
      'id': 7,
      'fieldId': 3,
      'type': 'SPRAYING',
      'status': 'PENDING',
      'date': '2026-11-05',
      'time': '07:30:00',
      'area': 12.5,
    });

    expect(op.type, OperationType.spraying);
    expect(op.pending, isTrue);
    expect(op.date, DateTime(2026, 11, 5));
    expect(shortTime(op.time), '07:30');
    expect(formatNumber(op.area), '12,5');
  });

  test('números no formato brasileiro', () {
    expect(formatNumber(10), '10');
    expect(formatNumber(2.25), '2,25');
    expect(formatNumber(null), '-');
    expect(formatNumber(1234567.89), '1.234.567,89');
    expect(formatNumber(1000), '1.000');
    expect(formatNumber(-2500.5), '-2.500,5');
    expect(formatNumber(999), '999');
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/format.dart';

void main() {
  test('formatMoney: R\$ com milhar em ponto e centavos em vírgula', () {
    expect(formatMoney(1234.5), 'R\$ 1.234,50');
    expect(formatMoney(0), 'R\$ 0,00');
    expect(formatMoney(1234567.891), 'R\$ 1.234.567,89');
    expect(formatMoney(-12.3), '-R\$ 12,30');
  });
  test('formatFixed: casas fixas e vírgula', () {
    expect(formatFixed(62.5, 2), '62,50');
    expect(formatFixed(1234.567, 2), '1.234,57');
    expect(formatFixed(10, 4), '10,0000');
  });
}

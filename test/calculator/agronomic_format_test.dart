import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/engine/core/java_decimal.dart';
import 'package:safralogic_mobile/features/calculator/engine/model/agronomic_format.dart';
import 'package:safralogic_mobile/features/calculator/engine/model/agronomic_rounding.dart';

/// Paridade de `AgronomicFormat` (texto da fita, pt-BR) e `AgronomicRounding`
/// (NBR 5891) com o Java: `test/fixtures/calculator/agronomic_format.json` foi
/// gerado por `AgronomicFormatVectorsTest` no backend.
void main() {
  final cases = (jsonDecode(File('test/fixtures/calculator/agronomic_format.json').readAsStringSync())['cases'] as List)
      .cast<Map<String, dynamic>>();

  test('operand, result, rounded e round dão o texto idêntico ao do Java', () {
    final failures = <String>[];
    for (final c in cases) {
      final value = JavaDecimal.parse(c['value'] as String);
      final scale = c['scale'] as int?;
      final actual = switch (c['op']) {
        'operand' => AgronomicFormat.operand(value),
        'result' => AgronomicFormat.result(value, scale!),
        'rounded' => AgronomicFormat.rounded(value, scale!),
        'round' => AgronomicRounding.round(value, scale!).toString(),
        _ => throw StateError('op ${c['op']}'),
      };
      if (actual != c['result']) failures.add('${c['op']} ${c['value']} @$scale: Java=${c['result']} Dart=$actual');
    }
    expect(cases.length, greaterThan(2000));
    expect(failures, isEmpty, reason: failures.take(15).join('\n'));
  });

  test('NBR 5891: o empate vai para o par (4,85 → 4,8; 4,75 → 4,8)', () {
    expect(AgronomicRounding.round(JavaDecimal.parse('4.85'), 1).toString(), '4.8');
    expect(AgronomicRounding.round(JavaDecimal.parse('4.75'), 1).toString(), '4.8');
  });
}

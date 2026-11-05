import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/engine/core/java_decimal.dart';

/// Paridade do `JavaDecimal` com o `java.math.BigDecimal`: cada caso de
/// `test/fixtures/calculator/java_decimal.json` foi gerado pelo Java
/// (`JavaDecimalVectorsTest`, no backend) com valor e escala.
void main() {
  final file = File('test/fixtures/calculator/java_decimal.json');
  final cases = (jsonDecode(file.readAsStringSync())['cases'] as List).cast<Map<String, dynamic>>();

  JavaDecimal d(String s) => JavaDecimal.parse(s);

  /// Roda a operação do Java e devolve o texto de `toString` ou o erro.
  String run(Map<String, dynamic> c) {
    final a = d(c['a'] as String);
    final b = c['b'] == null ? null : d(c['b'] as String);
    final op = c['op'] as String;
    if (op.startsWith('setScale:')) {
      final parts = op.split(':');
      final mode = parts[1] == 'HALF_EVEN' ? JavaRoundingMode.halfEven : JavaRoundingMode.halfUp;
      return a.setScale(int.parse(parts[2]), mode).toString();
    }
    return switch (op) {
      'parse' => a.toString(),
      'toPlainString' => a.toPlainString(),
      'stripTrailingZeros' => a.stripTrailingZeros().toString(),
      'signum' => a.signum.toString(),
      'abs' => a.abs().toString(),
      'negate' => a.negate().toString(),
      'toBigInteger' => a.toBigInt().toString(),
      'movePointRight' => a.movePointRight(int.parse(c['b'] as String)).toString(),
      'add' => a.add(b!).toString(),
      'subtract' => a.subtract(b!).toString(),
      'multiply' => a.multiply(b!).toString(),
      'compareTo' => a.compareTo(b!).toString(),
      'max' => a.max(b!).toString(),
      'min' => a.min(b!).toString(),
      'divideDecimal64' => a.divideDecimal64(b!).toString(),
      'divideExact' => a.divide(b!).toString(),
      _ => throw StateError('operação desconhecida: $op'),
    };
  }

  test('os vetores do Java existem e são numerosos', () {
    expect(cases.length, greaterThan(2000));
  });

  test('todas as operações dão o mesmo valor e a mesma escala do BigDecimal', () {
    final failures = <String>[];
    for (final c in cases) {
      final op = c['op'] as String;
      // movePointRight guarda o deslocamento em "b" (texto); as demais usam 2 operandos.
      String actual;
      try {
        actual = run(c);
      } on JavaArithmeticException {
        actual = 'ArithmeticException';
      }
      final expected = c['error'] ?? c['result'];
      if (actual != expected) failures.add('$op a=${c['a']} b=${c['b']}: Java=$expected Dart=$actual');
    }
    expect(failures, isEmpty, reason: failures.take(15).join('\n'));
  });

  test('a escala também confere (toString igual não basta em 1E+2 x 100)', () {
    var checked = 0;
    for (final c in cases) {
      if (c['scale'] == null) continue;
      final op = c['op'] as String;
      if (op == 'toPlainString') continue;
      final a = d(c['a'] as String);
      final b = c['b'] == null ? null : d(c['b'] as String);
      JavaDecimal? r;
      if (op == 'add') r = a.add(b!);
      if (op == 'multiply') r = a.multiply(b!);
      if (op == 'subtract') r = a.subtract(b!);
      if (op == 'divideDecimal64' && c['error'] == null) r = a.divideDecimal64(b!);
      if (r == null) continue;
      expect(r.scale, c['scale'], reason: '$op ${c['a']} ${c['b']}');
      checked++;
    }
    expect(checked, greaterThan(500));
  });
}

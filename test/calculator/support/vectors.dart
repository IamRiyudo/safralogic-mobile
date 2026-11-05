import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/engine/api/calculation_endpoints.dart';
import 'package:safralogic_mobile/features/calculator/engine/api/wire.dart';

import 'raw_json.dart';

/// Roda todos os casos de `test/fixtures/calculator/<file>` pelo roteador da
/// calculadora local e compara com o que o Java respondeu (JSON inteiro).
///
/// Regra do projeto: divergência nunca se resolve ajustando o teste. Se este
/// teste falha, ou o Dart está errado, ou o Java mudou (regere os vetores) ou o
/// Java está errado (relate; não corrija aqui).
void runVectorFile(String file, {bool Function(Map<String, Object?> testCase)? where}) {
  final root = decodeKeepingNumbers(File('test/fixtures/calculator/$file').readAsStringSync()) as Map<String, Object?>;
  var cases = (root['cases'] as List).cast<Map<String, Object?>>();
  if (where != null) cases = cases.where(where).toList();

  test('$file: ${cases.length} casos idênticos ao Java (JSON inteiro, valor e escala)', () {
    expect(cases, isNotEmpty);
    const endpoints = CalculationEndpoints();
    final failures = <String>[];
    var ok = 0;
    for (final c in cases) {
      final name = c['name'];
      final request = _plain(c['request']);
      final expected = c['expected'] as Map<String, Object?>;
      final endpoint = c['endpoint'] as String;
      final outcome = endpoint.startsWith('get:')
          ? endpoints.query(endpoint.substring(4), (request as Map).cast<String, Object?>())
          : endpoints.run(endpoint, request);
      String? difference;
      switch (expected['status']) {
        case 'ok':
          if (outcome is CalculationOk || outcome is CalculationListOk) {
            final tree = outcome is CalculationOk ? outcome.body : (outcome as CalculationListOk).items;
            difference = firstDifference(tree, expected['body']);
            // O que o app lê com jsonDecode também tem de bater.
            difference ??= firstDifference(toWire(tree), _wire(expected['body']));
            ok++;
          } else {
            difference = 'Java respondeu ok, Dart: $outcome';
          }
        case 'business':
          difference =
              outcome is CalculationBusinessError &&
                  outcome.code.code == expected['code'] &&
                  outcome.message == expected['message']
              ? null
              : 'Java business ${expected['code']} "${expected['message']}", Dart: ${_describe(outcome)}';
        case 'invalid':
          difference = outcome is CalculationInvalid && _sameList(outcome.violations, expected['violations'])
              ? null
              : 'Java invalid ${expected['violations']}, Dart: ${_describe(outcome)}';
        default:
          difference = 'status desconhecido ${expected['status']}';
      }
      if (difference != null) failures.add('$name: $difference');
    }
    expect(failures, isEmpty, reason: '${failures.length} divergências; primeiras:\n${failures.take(8).join('\n')}');
    expect(ok, greaterThan(0));
  });
}

/// O pedido guardado no vetor traz os números como texto (escala preservada).
Object? _plain(Object? node) {
  if (node is RawNumber) return node.value.scale == 0 ? int.parse(node.value.toString()) : node.value.toString();
  if (node is Map) return {for (final e in node.entries) e.key: _plain(e.value)};
  if (node is List) return [for (final i in node) _plain(i)];
  return node;
}

/// A árvore do Java com RawNumber -> num, como o `jsonDecode` do app.
Object? _wire(Object? node) => toWire(_plain2(node));

Object? _plain2(Object? node) {
  if (node is Map) return {for (final e in node.entries) e.key: _plain2(e.value)};
  if (node is List) return [for (final i in node) _plain2(i)];
  return node;
}

bool _sameList(List<String> a, Object? b) {
  if (b is! List || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

String _describe(CalculationOutcome o) => switch (o) {
  CalculationOk() || CalculationListOk() => 'ok',
  CalculationBusinessError(:final code, :final message) => 'business ${code.code} "$message"',
  CalculationInvalid(:final violations) => 'invalid $violations',
};

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/engine/rules_version.dart';

import 'support/fixtures.dart';

/// `rulesVersion` nos dois lados, igual: o Java grava a constante dele
/// (`AgronomicRules.RULES_VERSION`) em `rules_version.json.gz`.
void main() {
  test('a versão das regras do app é a do servidor', () {
    final javaVersion = (jsonDecode(readFixture('rules_version.json')) as Map)['rulesVersion'];
    expect(rulesVersion, javaVersion);
  });
}

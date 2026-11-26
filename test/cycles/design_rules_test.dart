import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';

void main() {
  test('botão só de texto tem forma de botão: borda e fundo, raio 8, nunca pílula (antipadrão 26 e 23)', () {
    final style = AppTheme.light().textButtonTheme.style!;
    expect(style.side?.resolve({}), isNotNull);
    expect(style.side!.resolve({})!.width, greaterThan(0));
    expect(style.backgroundColor?.resolve({}), isNotNull);
    expect(style.backgroundColor!.resolve({}), isNot(Colors.transparent));
    final shape = style.shape!.resolve({})! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(8));
    expect(style.minimumSize!.resolve({})!.height, greaterThanOrEqualTo(44));
  });

  test('nenhuma tela autenticada põe linha embaixo do título (antipadrão 24)', () {
    // Telas públicas e de acesso (login, recuperar e definir senha) ficam de fora:
    // quem chega de fora precisa da instrução do que fazer ali.
    final offenders = <String>[];
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') || file.path.contains('/features/auth/')) continue;
      final text = file.readAsStringSync();
      for (final m in RegExp(r'PageHeader\(([^;]*?)\)\s*[,;]', dotAll: true).allMatches(text)) {
        if (m.group(1)!.contains('subtitle:') && !file.path.endsWith('page_header.dart')) offenders.add(file.path);
      }
    }
    expect(offenders, isEmpty, reason: 'PageHeader com subtitle em: $offenders');
  });

  test('aviso não vai dentro de uma Surface que só o contém: cartão dentro de cartão (antipadrão 2)', () {
    final offenders = <String>[];
    final wrapped = RegExp(r'Surface\(\s*padding:[^,]*(?:\([^)]*\))?,\s*child:\s*AppAlert\(', dotAll: true);
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      if (wrapped.hasMatch(file.readAsStringSync())) offenders.add(file.path);
    }
    expect(offenders, isEmpty, reason: 'AppAlert sozinho dentro de Surface em: $offenders');
  });
}

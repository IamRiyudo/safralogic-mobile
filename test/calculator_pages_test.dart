import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/calculator_history_page.dart';
import 'package:safralogic_mobile/features/calculator/calculator_page.dart';
import 'package:safralogic_mobile/features/calculator/pdf_preview_page.dart';

import 'support/fake_backend.dart';
import 'support/laudos_support.dart';
import 'support/onda4_support.dart';

Future<Laudos> _pump(WidgetTester tester, Widget page, {SpyHandler? handler, double width = 390, List<Map<String, Object?>> history = const []}) async {
  final laudos = (await tester.runAsync(() => Laudos.open(handler: handler)))!;
  addTearDown(() => tester.runAsync(laudos.close));
  await tester.runAsync(() async {
    for (final item in history) {
      await laudos.seed('soil-calculations', item, parentEntity: 'fields', parentId: 3);
    }
  });
  await pumpWithLaudos(tester, laudos, page, width: width);
  return laudos;
}

Finder _input(String key) => find.descendant(of: find.byKey(Key('field-$key')), matching: find.byType(TextField));

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(_input(key), text);
  await tester.pump();
}

Future<void> _fillLiming(WidgetTester tester) async {
  await _type(tester, 'calcium', '2,5');
  await _type(tester, 'magnesium', '1,2');
  await _type(tester, 'potassium', '0,30');
  await _type(tester, 'potentialAcidity', '6,0');
  await _type(tester, 'limestonePrnt', '85');
  await tester.pump(calculatorDebounce + const Duration(milliseconds: 100));
  await settleDb(tester);
}

Map<String, Object?> _saved(int id, String method, Map<String, Object?> result, {String createdAt = '2026-11-05T14:32:00'}) => {
  'id': id,
  'fieldId': 3,
  'method': method,
  'result': result,
  'createdAt': createdAt,
};

Future<List<Map<String, dynamic>>> _queued(WidgetTester tester, Laudos laudos) async => [
  for (final e in (await tester.runAsync(laudos.local.outbox))!) jsonDecode(e.payloadJson) as Map<String, dynamic>,
];

void main() {
  for (final width in [320.0, 390.0, 1024.0]) {
    testWidgets('calculadora abre no método da região, com a V2 da cultura, em ${width.toInt()} px, sem rede', (tester) async {
      final laudos = await _pump(tester, const CalculatorPage(fieldId: 3), width: width);

      expect(tester.takeException(), isNull);
      expect(find.text('Calagem V%, Saturação por bases'), findsOneWidget);
      // V2 vem do manual da região para a cultura; PRNT nunca vem preenchido.
      expect(tester.widget<TextField>(_input('targetBaseSaturation')).controller!.text, '50');
      expect(tester.widget<TextField>(_input('limestonePrnt')).controller!.text, '');
      expect(tester.widget<TextField>(_input('areaHectares')).controller!.text, '40,0');
      expect(find.textContaining('Alvo da calagem preenchido pela cultura Soja'), findsOneWidget);
      expect(find.text('Falta informar: cálcio (Ca), magnésio (Mg), potássio (K), acidez potencial (H+Al), PRNT do calcário'),
          findsOneWidget);
      expect(find.text('Salvar'), findsOneWidget);
      expect(laudos.backend.requests, isEmpty);
    });
  }

  testWidgets('digitar os teores calcula no aparelho, mostra o resultado e salva no histórico e na fila', (tester) async {
    final laudos = await _pump(tester, const CalculatorPage(fieldId: 3));

    await _fillLiming(tester);
    expect(find.text('Calculando...'), findsNothing);
    expect(find.textContaining('t/ha'), findsWidgets);
    expect(laudos.backend.requests, isEmpty);

    await tester.tap(find.text('Salvar'));
    await settleDb(tester);

    expect(find.text('Salvo'), findsOneWidget);
    expect(find.textContaining('Este cálculo está no histórico'), findsOneWidget);
    final request = (await _queued(tester, laudos)).single;
    expect(request['method'], 'POST');
    expect(request['path'], matches(RegExp(r'^/fields/3/agro-calculations/liming\?clientRequestId=[0-9a-f-]{36}$')));
    // O app manda só a entrada; o servidor recalcula e grava.
    expect(request['body'], containsPair('targetBaseSaturation', anything));
    expect((request['body'] as Map).containsKey('dosePerHectareTons'), isFalse);
    final stored = (await tester.runAsync(() => laudos.local.data.all('soil-calculations')))!.single;
    expect(stored['method'], 'LIMING_BASE_SATURATION');
    expect(stored['id'], isNegative);
    expect((stored['result'] as Map)['dosePerHectareTons'], isNotNull);
    expect((stored['result'] as Map).containsKey('method'), isFalse);

    // Mudar um valor reabilita o botão para salvar outro cenário.
    await _type(tester, 'limestonePrnt', '90');
    expect(find.text('Salvar'), findsOneWidget);
  });

  testWidgets('o servidor recalcula com outro valor: a tela troca pelo oficial e avisa "era X, ficou Y"', (tester) async {
    final laudos = await _pump(
      tester,
      const CalculatorPage(fieldId: 3),
      handler: (r) => FakeReply(201, {
        'id': 77,
        'fieldId': 3,
        'method': 'LIMING_BASE_SATURATION',
        'result': {'dosePerHectareTons': '9.99'},
        'createdAt': '2026-11-05T14:32:00',
      }),
    );
    // Sem sinal até salvar: a resposta só chega depois.
    await _fillLiming(tester);
    final before = find.textContaining('t/ha');
    expect(before, findsWidgets);
    final local = (await tester.runAsync(() => laudos.local.data.all('soil-calculations')))!;
    expect(local, isEmpty);

    await tester.tap(find.text('Salvar'));
    await settleDb(tester);

    expect(find.textContaining('Recalculado no servidor: era '), findsOneWidget);
    expect(find.textContaining('ficou 9,99 t/ha de calcário'), findsOneWidget);
    expect(find.text('9,99 t/ha'), findsWidgets);
  });

  testWidgets('valor fora do limite mostra o erro inline depois de sair do campo e não calcula', (tester) async {
    await _pump(tester, const CalculatorPage(fieldId: 3));

    await _type(tester, 'calcium', '2,5');
    await _type(tester, 'magnesium', '1,2');
    await _type(tester, 'potassium', '0,30');
    await _type(tester, 'potentialAcidity', '6,0');
    await _type(tester, 'limestonePrnt', '0');
    await tester.tap(_input('areaHectares'));
    await tester.pump();

    expect(find.text('O PRNT deve ser maior que zero'), findsOneWidget);
    expect(find.text('Corrija: PRNT do calcário'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });

  group('histórico', () {
    final items = [
      _saved(2, 'GYPSUM_CLAY_CONTENT', {'dosePerHectareKg': '1750'}, createdAt: '2026-11-06T10:00:00'),
      _saved(1, 'LIMING_SMP_INDEX', {'dosePerHectareTons': 1.1}),
    ];

    testWidgets('lista do banco, do mais recente ao mais antigo, com total escrito', (tester) async {
      final laudos = await _pump(tester, const CalculatorHistoryPage(fieldId: 3), history: items);

      expect(find.text('Gessagem (Circular Técnica 32)'), findsOneWidget);
      expect(find.text('1.750 kg/ha de gesso'), findsOneWidget);
      expect(find.text('1,10 t/ha de calcário'), findsOneWidget);
      expect(find.text('Mostrando 2 de 2'), findsOneWidget);
      expect(find.text('Carregar mais'), findsNothing);
      expect(laudos.backend.requests, isEmpty);
    });

    testWidgets('paginada de 20 em 20, com carregar mais', (tester) async {
      await _pump(tester, const CalculatorHistoryPage(fieldId: 3), history: [
        for (var i = 1; i <= 25; i++) _saved(i, 'LIMING_SMP_INDEX', {'dosePerHectareTons': 1.1}, createdAt: '2026-10-${(i + 1).toString().padLeft(2, '0')}T10:00:00'),
      ]);
      expect(find.text('Mostrando 20 de 25'), findsOneWidget);
      await tester.ensureVisible(find.text('Carregar mais'));
      await tester.tap(find.text('Carregar mais'));
      await settleDb(tester);
      expect(find.text('Mostrando 25 de 25'), findsOneWidget);
    });

    testWidgets('histórico vazio explica como salvar um cálculo', (tester) async {
      await _pump(tester, const CalculatorHistoryPage(fieldId: 3));
      expect(find.text('Nenhum cálculo salvo'), findsOneWidget);
    });

    testWidgets('excluir pede confirmação, some do histórico e o DELETE sobe pela fila', (tester) async {
      final laudos = await _pump(tester, const CalculatorHistoryPage(fieldId: 3), history: items, handler: (r) => FakeReply(204));

      await tester.tap(find.byTooltip('Excluir cálculo de Gessagem (Circular Técnica 32)'));
      await tester.pumpAndSettle();
      expect(find.text('Excluir cálculo do histórico'), findsOneWidget);
      await tester.tap(find.text('Excluir cálculo'));
      await settleDb(tester);

      expect(find.text('Gessagem (Circular Técnica 32)'), findsNothing);
      expect(laudos.backend.where('DELETE', '/agro-calculations/2'), hasLength(1));
    });

    testWidgets('CSV sem sinal é montado no aparelho e a tela avisa que o oficial vem do servidor', (tester) async {
      await _pump(tester, const CalculatorHistoryPage(fieldId: 3), history: items);
      await tester.tap(find.text('Exportar CSV'));
      await settleDb(tester);
      expect(find.textContaining('Sem sinal: o CSV foi montado no aparelho'), findsOneWidget);
    });

    testWidgets('PDF de cálculo que ainda não subiu abre como prévia do aparelho, avisada na tela', (tester) async {
      final original = calculationPdfViewer;
      calculationPdfViewer = (bytes, name) => Text('visor: $name, ${bytes.length > 4 ? String.fromCharCodes(bytes.take(5)) : ''}');
      addTearDown(() => calculationPdfViewer = original);
      final laudos = await _pump(tester, const CalculatorPage(fieldId: 3));
      await _fillLiming(tester);
      await tester.tap(find.text('Salvar'));
      await settleDb(tester);
      await tester.tap(find.text('Ver no histórico'));
      await settleDb(tester);
      await tester.tap(find.text('Ver PDF'));
      await settleDb(tester);
      expect(find.textContaining('Prévia gerada no aparelho, sem sinal'), findsOneWidget);
      expect(find.textContaining('não vale como o documento oficial'), findsOneWidget);
      expect(find.textContaining('visor: previa-gerada-no-aparelho-calculo-'), findsOneWidget);
      expect(find.textContaining('%PDF-'), findsOneWidget);
      expect(laudos.backend.requests.where((r) => r.path.contains('/pdf')), isEmpty);
    });
  });
}

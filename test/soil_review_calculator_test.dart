import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/calculator_page.dart';
import 'package:safralogic_mobile/features/soil/review/calculator_layer_picker.dart';
import 'package:safralogic_mobile/features/soil/review/review_models.dart';

import 'support/laudos_support.dart';
import 'support/soil_review_support.dart';

/// A calculadora do talhão 3 com um laudo lido no banco e as camadas dadas.
Future<Laudos> _pump(WidgetTester tester, {List<Map<String, Object?>>? layers, bool analysis = true}) async {
  final laudos = (await tester.runAsync(Laudos.open))!;
  addTearDown(() => tester.runAsync(laudos.close));
  await tester.runAsync(() async {
    if (analysis) {
      await laudos.local.seed('soil-analyses', analysisJson(fieldId: 3), parentEntity: 'fields', parentId: 3);
      for (final layer in layers ?? [layerJson(consistency: 'OK'), deepLayerJson()]) {
        await laudos.seedLayer(layer);
      }
    }
  });
  await pumpWithLaudos(tester, laudos, const CalculatorPage(fieldId: 3));
  // A região de GO indica a calagem; estes testes usam a tecla de índices.
  await tester.tap(find.byKey(const Key('choice-method')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Índices').last);
  await settleDb(tester);
  return laudos;
}

String _typed(WidgetTester tester, String key) => tester
    .widget<TextField>(find.descendant(of: find.byKey(Key('field-$key')), matching: find.byType(TextField)))
    .controller!
    .text;

void main() {
  test('os teores da camada viram a digitação da calculadora, sem converter nada', () {
    final values = calculatorValuesFromLayer(SoilLayer.fromJson(layerJson()));
    expect(values['unit'], 'CMOLC_DM3');
    expect(values['calcium'], '2,5');
    expect(values['potassium'], '0,2992');
    expect(values['potentialAcidity'], '6');
    expect(values['clayContent'], '35');
    expect(values['limingClayContent'], '35');
    expect(values['clayUnit'], 'PERCENT');
    // Campo ausente no laudo fica em branco, nunca zero.
    expect(values['sodium'], '');
    expect(values['smpIndex'], '');
  });

  test('avisos: valor fora da faixa primeiro e depois o índice que não bate', () {
    final warnings = layerWarnings(SoilLayer.fromJson({...deepLayerJson(), 'indexChecks': layerJson()['indexChecks']}));
    expect(warnings.first, startsWith('potássio (K) lido como 117'));
    expect(warnings.last, 'O índice saturação por bases (V%) recalculado é 40%, e o laudo imprime 48%. Releia as bases e o H+Al.');
  });

  testWidgets('sem laudo lido o seletor não aparece e a calculadora segue como era', (tester) async {
    await _pump(tester, analysis: false);
    expect(find.text('Preencher a partir de um laudo'), findsNothing);
    expect(find.text('Teores do laudo'), findsOneWidget);
  });

  testWidgets('escolher o laudo e a camada preenche os teores e o salvar leva a origem do laudo', (tester) async {
    final laudos = await _pump(tester);
    expect(find.text('Preencher a partir de um laudo'), findsOneWidget);

    await tester.tap(find.byKey(const Key('layer-picker-analysis')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('laudo-lab.pdf, Lab Solo Vivo'));
    await settleDb(tester);
    expect(find.byKey(const Key('layer-picker-layer')), findsOneWidget);
    await tester.tap(find.byKey(const Key('layer-picker-layer')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('0–20 cm').last);
    await settleDb(tester);

    expect(_typed(tester, 'calcium'), '2,5');
    expect(_typed(tester, 'potassium'), '0,2992');
    expect(find.textContaining('Campos preenchidos a partir de laudo-lab.pdf, 0–20 cm'), findsOneWidget);

    await tester.tap(find.text('Salvar'));
    await settleDb(tester);
    final save = jsonDecode((await tester.runAsync(laudos.local.outbox))!.single.payloadJson) as Map<String, dynamic>;
    expect(save['path'], matches(RegExp(r'^/fields/3/agro-calculations/soil-fertility-indices\?clientRequestId=[0-9a-f-]{36}&soilAnalysisLayerId=10$')));
    final saved = (await tester.runAsync(() => laudos.local.data.all('soil-calculations')))!.single;
    expect(saved['reportOrigin'], 'laudo-lab.pdf, Lab Solo Vivo, camada de 0 a 20 cm');
  });

  testWidgets('voltar a digitar à mão tira a origem do laudo do salvar', (tester) async {
    final laudos = await _pump(tester, layers: [layerJson(consistency: 'OK')]);
    await tester.tap(find.byKey(const Key('layer-picker-analysis')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('laudo-lab.pdf, Lab Solo Vivo'));
    await settleDb(tester);
    expect(_typed(tester, 'calcium'), '2,5');

    await tester.tap(find.byKey(const Key('layer-picker-analysis')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Digitar os teores manualmente'));
    await settleDb(tester);
    await tester.tap(find.text('Salvar'));
    await settleDb(tester);
    final save = jsonDecode((await tester.runAsync(laudos.local.outbox))!.single.payloadJson) as Map<String, dynamic>;
    expect(save['path'], isNot(contains('soilAnalysisLayerId')));
  });

  testWidgets('laudo por amostra só oferece as ligadas a este talhão', (tester) async {
    await _pump(
      tester,
      layers: [
        layerJson(depthFrom: null, depthTo: null, sampleLabel: 'A-1', fieldId: 3),
        layerJson(id: 12, rowIndex: 1, depthFrom: null, depthTo: null, sampleLabel: 'B-2', fieldId: 2),
      ],
    );
    await tester.tap(find.byKey(const Key('layer-picker-analysis')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('laudo-lab.pdf, Lab Solo Vivo'));
    await settleDb(tester);
    // Só uma amostra é deste talhão: já vem aplicada, sem pedir para escolher.
    expect(find.byKey(const Key('layer-picker-layer')), findsNothing);
    expect(find.textContaining('Campos preenchidos a partir de laudo-lab.pdf, A-1'), findsOneWidget);
  });
}

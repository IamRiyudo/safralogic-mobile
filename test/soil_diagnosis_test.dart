import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/soil/soil_diagnosis_page.dart';
import 'package:safralogic_mobile/features/soil/soil_models.dart';

import 'support/laudos_support.dart';

SoilAnalysis get _analysis => SoilAnalysis.fromJson({
  'id': 5,
  'fieldId': 3,
  'fileName': 'laudo.pdf',
  'objectKey': 'k',
  'extractionStatus': 'EXTRACTED',
  'createdAt': '2026-10-20T10:00:00',
});

Future<Laudos> _pump(WidgetTester tester, {bool layers = true, Map<String, Object?>? layer}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final laudos = (await tester.runAsync(Laudos.open))!;
  addTearDown(() => tester.runAsync(laudos.close));
  await tester.runAsync(() async {
    await laudos.seedAnalysis();
    if (layers) await laudos.seedLayer(layer ?? layerOf());
  });
  await tester.pumpWidget(MaterialApp(home: SoilDiagnosisPage(analysis: _analysis, repository: laudos.soil)));
  await settleDb(tester);
  return laudos;
}

void main() {
  test('rótulos dos métodos seguem os do sistema web e código desconhecido não some', () {
    expect(calculationMethodLabel('LIMING_SMP_INDEX'), 'Calagem (índice SMP)');
    expect(calculationMethodLabel('GYPSUM_BOLETIM_100'), 'Gessagem (Boletim 100, SP)');
    expect(calculationMethodLabel('NOVO_METODO'), 'NOVO_METODO');
  });

  test('só laudo lido ou revisado pode ser diagnosticado', () {
    expect(ExtractionState.extracted.canDiagnose, isTrue);
    expect(ExtractionState.reviewed.canDiagnose, isTrue);
    expect(ExtractionState.pending.canDiagnose, isFalse);
    expect(ExtractionState.failed.canDiagnose, isFalse);
  });

  testWidgets('abrir gera no aparelho, lista os cálculos e deixa um pedido na fila', (tester) async {
    final laudos = await _pump(tester);
    expect(find.text('Diagnóstico do laudo'), findsOneWidget);
    expect(find.text('Índices do solo'), findsOneWidget);
    expect(find.text('Balanço de cátions'), findsOneWidget);
    expect(find.text('Calagem (saturação por bases)'), findsOneWidget);
    expect(find.textContaining('cálculos para o histórico'), findsOneWidget);
    expect(find.textContaining('quando o aparelho enviar o pedido ao servidor'), findsOneWidget);
    final queued = (await tester.runAsync(laudos.local.outbox))!;
    expect(queued.where((e) => e.kind == 'diagnose'), hasLength(1));
  });

  testWidgets('camada que não confere aparece nas pendências por extenso', (tester) async {
    await _pump(tester, layer: {...layerOf(), 'consistencyStatus': 'DIVERGENT'});
    expect(find.text('Nenhum cálculo gerado'), findsOneWidget);
    expect(find.text('Pendências'), findsOneWidget);
    expect(find.textContaining('teores que não batem com o laudo'), findsOneWidget);
  });

  testWidgets('sem camadas no aparelho mostra o motivo e tentar de novo relê o banco', (tester) async {
    final laudos = await _pump(tester, layers: false);
    expect(find.textContaining('ainda não tem camadas lidas neste aparelho'), findsOneWidget);
    await tester.runAsync(() => laudos.seedLayer(layerOf()));
    await tester.tap(find.text('Tentar de novo'));
    await settleDb(tester);
    expect(find.text('Índices do solo'), findsOneWidget);
  });
}

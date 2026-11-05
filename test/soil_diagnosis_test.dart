import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/soil/soil_diagnosis_page.dart';
import 'package:safralogic_mobile/features/soil/soil_models.dart';
import 'package:safralogic_mobile/features/soil/soil_repository.dart';

import 'support/fake_backend.dart';
import 'support/onda4_support.dart';

SoilAnalysis get _analysis => SoilAnalysis.fromJson({
  'id': 5,
  'fieldId': 3,
  'fileName': 'laudo.pdf',
  'objectKey': 'k',
  'extractionStatus': 'EXTRACTED',
  'createdAt': '2026-10-20T10:00:00',
});

Future<SpyBackend> _pump(WidgetTester tester, SpyHandler handler) async {
  final backend = SpyBackend(handler);
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: SoilDiagnosisPage(analysis: _analysis, repository: SoilRepository(dioOn(backend)))));
  await tester.pumpAndSettle();
  return backend;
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

  testWidgets('abrir gera uma vez, lista os cálculos e as pendências por extenso', (tester) async {
    final backend = await _pump(tester, (r) => FakeReply(200, {
      'generated': [
        {'method': 'LIMING_BASE_SATURATION', 'calculationId': 11, 'layer': 'camada de 0 a 20 cm'},
        {'method': 'SOIL_FERTILITY_INDICES', 'calculationId': 12, 'layer': 'camada de 0 a 20 cm'},
      ],
      'pending': ['Calagem: escolha o V2 de Milho pelo manual, pois a Circular Técnica 33 afirma V 50% só para a soja.'],
    }));
    expect(backend.where('POST', '/soil-analyses/5/diagnosis'), hasLength(1));
    expect(find.text('2 cálculos no histórico'), findsOneWidget);
    expect(find.text('Calagem (saturação por bases)'), findsOneWidget);
    expect(find.text('Índices do solo'), findsOneWidget);
    expect(find.text('Pendências'), findsOneWidget);
    expect(find.textContaining('só para a soja'), findsOneWidget);
  });

  testWidgets('nada gerado é dito em texto', (tester) async {
    await _pump(tester, (r) => FakeReply(200, {'generated': [], 'pending': []}));
    expect(find.text('Nenhum cálculo gerado'), findsOneWidget);
    expect(find.text('Pendências'), findsNothing);
  });

  testWidgets('erro mostra a mensagem e tentar de novo gera outra vez', (tester) async {
    var fail = true;
    final backend = await _pump(tester, (r) => fail
        ? serverError(404, 'Laudo não encontrado')
        : FakeReply(200, {'generated': [], 'pending': []}));
    expect(find.text('Laudo não encontrado'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Tentar de novo'));
    await tester.pumpAndSettle();
    expect(backend.where('POST', '/soil-analyses/5/diagnosis'), hasLength(2));
    expect(find.text('Nenhum cálculo gerado'), findsOneWidget);
  });
}

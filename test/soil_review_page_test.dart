import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/soil/review/soil_review_page.dart';
import 'package:safralogic_mobile/features/soil/soil_tab.dart';

import 'support/laudos_support.dart';
import 'support/onda4_support.dart';
import 'support/soil_review_support.dart';

Future<Laudos> _pump(
  WidgetTester tester, {
  Map<String, Object?>? analysis,
  List<Map<String, Object?>>? layers,
  double width = 390,
  int analysisId = 5,
  Future<void> Function(Laudos laudos)? before,
}) async {
  final laudos = (await tester.runAsync(Laudos.open))!;
  addTearDown(() => tester.runAsync(laudos.close));
  await tester.runAsync(() async {
    await laudos.seed('soil-analyses', analysis ?? analysisJson(), parentEntity: 'fields', parentId: 3);
    for (final layer in layers ?? [layerJson(), deepLayerJson()]) {
      await laudos.seedLayer(layer);
    }
    await before?.call(laudos);
  });
  await pumpScreen(
    tester,
    SoilReviewPage(
      analysisId: analysisId,
      fileName: 'laudo-lab.pdf',
      repository: laudos.review,
      farmFields: const [(id: 3, name: 'Talhão 3')],
      loadPdf: () async => Uint8List.fromList([1, 2, 3]),
      pdfViewerBuilder: (context, bytes, name) => Text('visor: $name, ${bytes.length} bytes'),
    ),
    width: width,
  );
  await settleDb(tester);
  return laudos;
}

void main() {
  testWidgets('lista as camadas com a situação e diz que a leitura ainda não foi revisada', (tester) async {
    final laudos = await _pump(tester);
    expect(find.text('laudo-lab.pdf'), findsOneWidget);
    expect(find.text('Lab Solo Vivo'), findsOneWidget);
    expect(find.text('Lido pela IA, ainda não revisado'), findsOneWidget);
    expect(find.text('Profundidades'), findsOneWidget);
    expect(find.text('0–20 cm'), findsOneWidget);
    expect(find.text('20–40 cm'), findsOneWidget);
    expect(find.text('Atenção'), findsNWidgets(2));
    expect(find.text('Página 1, linha "0-20 cm"'), findsOneWidget);
    expect(laudos.backend.requests, isEmpty);
  });

  testWidgets('laudo revisado mostra a data da revisão', (tester) async {
    await _pump(tester, analysis: analysisJson(status: 'REVIEWED', reviewedAt: '2026-11-04T09:00:00'));
    expect(find.text('Revisado em 04/11/2026'), findsOneWidget);
  });

  testWidgets('laudo que ainda está sendo lido não mostra camadas e explica', (tester) async {
    await _pump(tester, analysis: analysisJson(status: 'PENDING'), layers: []);
    expect(find.text('A IA ainda está lendo este laudo'), findsOneWidget);
  });

  testWidgets('leitura que falhou diz que não há teores e aponta a calculadora', (tester) async {
    await _pump(tester, analysis: analysisJson(status: 'FAILED'), layers: []);
    expect(find.text('Não há teores lidos para revisar'), findsOneWidget);
    expect(find.textContaining('digitá-los na calculadora'), findsOneWidget);
  });

  testWidgets('laudo escolhido sem sinal, ainda não enviado: diz que a leitura só vem depois de enviar', (tester) async {
    final laudos = (await tester.runAsync(Laudos.open))!;
    addTearDown(() => tester.runAsync(laudos.close));
    final created = (await tester.runAsync(() => laudos.soil.upload(3, pdfBytes(), 'novo.pdf')))!;
    await pumpScreen(
      tester,
      SoilReviewPage(
        analysisId: created.id,
        fileName: 'novo.pdf',
        repository: laudos.review,
        loadPdf: () async => Uint8List(1),
      ),
    );
    await settleDb(tester);
    expect(find.text('Este laudo ainda não foi enviado'), findsOneWidget);
    expect(find.textContaining('A leitura por IA só acontece depois de enviar'), findsOneWidget);
  });

  testWidgets('laudo por amostra pede o talhão e marca a amostra sem ligação', (tester) async {
    await _pump(
      tester,
      layers: [
        layerJson(depthFrom: null, depthTo: null, sampleLabel: '122913/19'),
        layerJson(id: 12, rowIndex: 1, depthFrom: null, depthTo: null, sampleLabel: '122914/19', fieldId: 3),
      ],
    );
    expect(find.text('Amostras'), findsOneWidget);
    expect(find.text('sem talhão ligado'), findsNothing); // a origem do PDF vem junto
    expect(find.textContaining('sem talhão ligado'), findsOneWidget);
    await tester.tap(find.byKey(const Key('layer-10')));
    await settleDb(tester);
    expect(find.text('De qual talhão é esta amostra?'), findsOneWidget);
  });

  testWidgets('abrir a camada, confirmar e voltar: a confirmação sobe pela fila e a lista segue igual', (tester) async {
    final laudos = await _pump(tester);
    await tester.tap(find.byKey(const Key('layer-10')));
    await settleDb(tester);
    expect(find.text('Camada 0–20 cm'), findsOneWidget);
    await tester.tap(find.byKey(const Key('review-save')));
    await settleDb(tester);
    final queued = (await tester.runAsync(laudos.local.outbox))!.map((e) => jsonDecode(e.payloadJson) as Map).toList();
    expect(queued.single['path'], '/soil-analyses/5/layers/10');
    await tester.pageBack();
    await settleDb(tester);
    // A situação e a data da revisão são do servidor e voltam com a resposta.
    expect(find.text('Atenção'), findsNWidgets(2));
  });

  testWidgets('"Ver o PDF" abre o visor com os bytes do aparelho', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('review-open-pdf')));
    await settleDb(tester);
    expect(find.text('visor: laudo-lab.pdf, 3 bytes'), findsOneWidget);
  });

  testWidgets('a aba Laudos oferece "Revisar leitura" só para laudo já lido e abre a revisão', (tester) async {
    final laudos = (await tester.runAsync(Laudos.open))!;
    addTearDown(() => tester.runAsync(laudos.close));
    await tester.runAsync(() async {
      await laudos.seed('soil-analyses', analysisJson(), parentEntity: 'fields', parentId: 3);
      await laudos.seed('soil-analyses', {...analysisJson(status: 'PENDING'), 'id': 6, 'fileName': 'lendo.pdf'},
          parentEntity: 'fields', parentId: 3);
      await laudos.seedLayer(layerJson());
    });
    await pumpPage(
      tester,
      SoilTab(
        fieldId: 3,
        repository: laudos.soil,
        reviewRepository: laudos.review,
        pdfViewerBuilder: (context, bytes, name) => Text('visor: $name'),
      ),
    );
    await settleDb(tester);
    expect(find.text('Revisar leitura'), findsOneWidget);
    expect(find.byKey(const Key('review-6')), findsNothing);
    await tester.tap(find.byKey(const Key('review-5')));
    await settleDb(tester);
    expect(find.text('Revisar leitura do laudo'), findsOneWidget);
    expect(find.text('0–20 cm'), findsOneWidget);
  });
}

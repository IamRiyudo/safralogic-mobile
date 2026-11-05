import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/soil/review/soil_review_page.dart';
import 'package:safralogic_mobile/features/soil/review/review_repository.dart';
import 'package:safralogic_mobile/features/soil/soil_repository.dart';
import 'package:safralogic_mobile/features/soil/soil_tab.dart';

import 'support/fake_backend.dart';
import 'support/onda4_support.dart';
import 'support/soil_review_support.dart';

Future<SpyBackend> _pump(WidgetTester tester, SpyHandler handler, {double width = 390}) async {
  final backend = SpyBackend(handler, bytesFor: (r) => r.path.startsWith('/soil-analyses/pdf/') ? Uint8List(4) : null);
  await pumpScreen(
    tester,
    SoilReviewPage(
      analysisId: 5,
      fileName: 'laudo-lab.pdf',
      repository: SoilReviewRepository(dioOn(backend)),
      farmFields: const [(id: 3, name: 'Talhão 3')],
      loadPdf: () async => Uint8List.fromList([1, 2, 3]),
      pdfViewerBuilder: (context, bytes, name) => Text('visor: $name, ${bytes.length} bytes'),
    ),
    width: width,
  );
  await tester.pumpAndSettle();
  return backend;
}

void main() {
  testWidgets('lista as camadas com a situação e diz que a leitura ainda não foi revisada', (tester) async {
    await _pump(tester, (r) => reviewReply(r));
    expect(find.text('laudo-lab.pdf'), findsOneWidget);
    expect(find.text('Lab Solo Vivo'), findsOneWidget);
    expect(find.text('Lido pela IA, ainda não revisado'), findsOneWidget);
    expect(find.text('Profundidades'), findsOneWidget);
    expect(find.text('0–20 cm'), findsOneWidget);
    expect(find.text('20–40 cm'), findsOneWidget);
    expect(find.text('Atenção'), findsNWidgets(2));
    expect(find.text('Página 1, linha "0-20 cm"'), findsOneWidget);
  });

  testWidgets('laudo revisado mostra a data da revisão', (tester) async {
    await _pump(tester, (r) => reviewReply(r, analysis: analysisJson(status: 'REVIEWED', reviewedAt: '2026-11-04T09:00:00')));
    expect(find.text('Revisado em 04/11/2026'), findsOneWidget);
  });

  testWidgets('laudo que ainda está sendo lido não busca camadas e explica', (tester) async {
    final backend = await _pump(tester, (r) => reviewReply(r, analysis: analysisJson(status: 'PENDING')));
    expect(find.text('A IA ainda está lendo este laudo'), findsOneWidget);
    expect(backend.where('GET', '/soil-analyses/5/layers'), isEmpty);
  });

  testWidgets('leitura que falhou diz que não há teores e aponta a calculadora', (tester) async {
    await _pump(tester, (r) => reviewReply(r, analysis: analysisJson(status: 'FAILED')));
    expect(find.text('Não há teores lidos para revisar'), findsOneWidget);
    expect(find.textContaining('digitá-los na calculadora'), findsOneWidget);
  });

  testWidgets('erro de rede mostra o aviso e tenta de novo', (tester) async {
    var online = false;
    await _pump(tester, (r) => online ? reviewReply(r) : throw StateError('sem rede'));
    expect(find.textContaining('Sem sinal com o servidor'), findsOneWidget);
    online = true;
    await tester.tap(find.text('Tentar de novo'));
    await tester.pumpAndSettle();
    expect(find.text('0–20 cm'), findsOneWidget);
  });

  testWidgets('laudo por amostra pede o talhão e marca a amostra sem ligação', (tester) async {
    await _pump(
      tester,
      (r) => reviewReply(r, layers: [
        layerJson(depthFrom: null, depthTo: null, sampleLabel: '122913/19'),
        layerJson(id: 12, rowIndex: 1, depthFrom: null, depthTo: null, sampleLabel: '122914/19', fieldId: 3),
      ]),
    );
    expect(find.text('Amostras'), findsOneWidget);
    expect(find.text('sem talhão ligado'), findsNothing); // a origem do PDF vem junto
    expect(find.textContaining('sem talhão ligado'), findsOneWidget);
    await tester.tap(find.byKey(const Key('layer-10')));
    await tester.pumpAndSettle();
    expect(find.text('De qual talhão é esta amostra?'), findsOneWidget);
  });

  testWidgets('abrir a camada, salvar e voltar atualiza a situação e a data da revisão', (tester) async {
    var reviewed = false;
    final backend = await _pump(tester, (r) {
      if (r.method == 'PATCH') {
        reviewed = true;
        return FakeReply(200, layerJson(consistency: 'OK'));
      }
      if (r.method == 'GET' && r.path == '/soil-analyses/5' && reviewed) {
        return FakeReply(200, analysisJson(status: 'REVIEWED', reviewedAt: '2026-11-05T10:00:00'));
      }
      return reviewReply(r);
    });
    await tester.tap(find.byKey(const Key('layer-10')));
    await tester.pumpAndSettle();
    expect(find.text('Camada 0–20 cm'), findsOneWidget);
    await tester.tap(find.byKey(const Key('review-save')));
    await tester.pumpAndSettle();
    expect(backend.where('PATCH', '/soil-analyses/5/layers/10'), hasLength(1));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Revisado em 05/11/2026'), findsOneWidget);
    expect(find.text('Atenção'), findsOneWidget);
    expect(find.text('Confere'), findsOneWidget);
  });

  testWidgets('"Ver o PDF" abre o visor com os bytes baixados', (tester) async {
    await _pump(tester, (r) => reviewReply(r));
    await tester.tap(find.byKey(const Key('review-open-pdf')));
    await tester.pumpAndSettle();
    expect(find.text('visor: laudo-lab.pdf, 3 bytes'), findsOneWidget);
  });

  testWidgets('a aba Laudos oferece "Revisar leitura" só para laudo já lido e abre a revisão', (tester) async {
    final backend = SpyBackend((r) {
      if (r.method == 'GET' && r.path == '/fields/3/soil-analyses') {
        return FakeReply(200, {
          'content': [
            analysisJson(),
            {...analysisJson(status: 'PENDING'), 'id': 6, 'fileName': 'lendo.pdf'},
          ],
          'page': {'number': 0, 'size': 20, 'totalElements': 2, 'totalPages': 1},
        });
      }
      return reviewReply(r);
    });
    await pumpPage(
      tester,
      SoilTab(
        fieldId: 3,
        repository: SoilRepository(dioOn(backend)),
        reviewRepository: SoilReviewRepository(dioOn(backend)),
        pdfViewerBuilder: (context, bytes, name) => Text('visor: $name'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Revisar leitura'), findsOneWidget);
    expect(find.byKey(const Key('review-6')), findsNothing);
    await tester.tap(find.byKey(const Key('review-5')));
    await tester.pumpAndSettle();
    expect(find.text('Revisar leitura do laudo'), findsOneWidget);
    expect(find.text('0–20 cm'), findsOneWidget);
  });
}

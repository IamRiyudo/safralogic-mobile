import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/pdf/pdf_viewer_page.dart';
import 'package:safralogic_mobile/features/soil/pick_pdf.dart';
import 'package:safralogic_mobile/features/soil/soil_repository.dart';
import 'package:safralogic_mobile/features/soil/soil_tab.dart';

import 'support/fake_backend.dart';
import 'support/laudos_support.dart';
import 'support/onda4_support.dart';

PickedPdf _pdf({String name = 'laudo.pdf', int size = 100}) => PickedPdf(name: name, bytes: pdfBytes(size: size));

Future<Laudos> _pump(
  WidgetTester tester, {
  List<Map<String, Object?>> analyses = const [],
  SpyHandler? handler,
  PickPdf? pick,
  double width = 390,
  VoidCallback? onOpenCalculator,
}) async {
  final laudos = (await tester.runAsync(() => Laudos.open(handler: handler)))!;
  addTearDown(() => tester.runAsync(laudos.close));
  await tester.runAsync(() async {
    for (final a in analyses) {
      await laudos.seed('soil-analyses', a, parentEntity: 'fields', parentId: 3);
    }
  });
  await pumpPage(
    tester,
    SoilTab(
      fieldId: 3,
      repository: laudos.soil,
      pickPdf: pick ?? () async => null,
      pdfViewerBuilder: (context, bytes, name) => Text('visor: $name, ${bytes.length} bytes'),
      onOpenCalculator: onOpenCalculator,
    ),
    width: width,
  );
  await settleDb(tester);
  return laudos;
}

Map<String, Object?> _analysis(int id, String? status, {String name = 'laudo.pdf'}) =>
    {...analysisJsonOf(id: id, status: status ?? 'PENDING', name: name), 'extractionStatus': status, 'labName': null};

void main() {
  testWidgets('lista vazia explica o que enviar e não chama a rede', (tester) async {
    final laudos = await _pump(tester);
    expect(find.text('Nenhum laudo enviado'), findsOneWidget);
    expect(laudos.backend.requests, isEmpty);
  });

  testWidgets('cada laudo mostra a leitura em texto e só o lido tem diagnóstico', (tester) async {
    await _pump(tester, analyses: [
      _analysis(1, 'EXTRACTED', name: 'a.pdf'),
      _analysis(2, 'REVIEWED', name: 'b.pdf'),
      _analysis(3, 'FAILED', name: 'c.pdf'),
      _analysis(4, 'PENDING', name: 'd.pdf'),
    ]);
    expect(find.text('Leitura: a revisar'), findsOneWidget);
    expect(find.text('Leitura: revisada'), findsOneWidget);
    expect(find.text('Leitura: não lida'), findsOneWidget);
    expect(find.text('Leitura: lendo'), findsOneWidget);
    expect(find.text('Gerar diagnóstico'), findsNWidgets(2));
    expect(find.text('A leitura automática falhou. O PDF continua disponível.'), findsOneWidget);
    expect(find.text('Enviado em 20/10/2026'), findsNWidgets(4));
  });

  testWidgets('sem sinal: enviar guarda o PDF, mostra "Aguardando envio" e diz que a leitura só vem depois', (tester) async {
    final laudos = await _pump(tester, pick: () async => _pdf(name: 'solo-2026.pdf'));
    await tester.tap(find.text('Enviar laudo'));
    await settleDb(tester);

    expect(find.text('Laudo guardado no aparelho'), findsOneWidget);
    expect(find.text('Aguardando envio'), findsOneWidget);
    expect(find.textContaining('A leitura por IA só começa depois de enviar'), findsOneWidget);
    // Sem leitura, não há o que revisar nem diagnosticar.
    expect(find.text('Revisar leitura'), findsNothing);
    expect(find.text('Gerar diagnóstico'), findsNothing);
    expect(find.text('Excluir'), findsOneWidget);
    final queued = (await tester.runAsync(laudos.local.outbox))!;
    expect(queued, hasLength(1));
    expect(queued.single.payloadJson, contains('"filePath"'));
  });

  testWidgets('com sinal: sobe em multipart e a lista troca o aguardando pelo laudo do servidor', (tester) async {
    final laudos = await _pump(
      tester,
      pick: () async => _pdf(name: 'solo-2026.pdf'),
      handler: (r) => FakeReply(201, analysisJsonOf(id: 9, status: 'PENDING', name: 'solo-2026.pdf')),
    );
    await tester.tap(find.text('Enviar laudo'));
    await settleDb(tester);
    final post = laudos.backend.where('POST', '/fields/3/soil-analyses').single;
    expect(post.form.files.single.value.contentType.toString(), 'application/pdf');
    expect(find.text('Aguardando envio'), findsNothing);
    expect(find.text('Leitura: lendo'), findsOneWidget);
  });

  testWidgets('arquivo que não é PDF é recusado no aparelho, sem guardar nada', (tester) async {
    final laudos = await _pump(tester, pick: () async => _pdf(name: 'foto-do-laudo.jpg'));
    await tester.tap(find.text('Enviar laudo'));
    await settleDb(tester);
    expect(find.textContaining('Esse arquivo não é PDF'), findsOneWidget);
    expect(await tester.runAsync(laudos.local.outbox), isEmpty);
  });

  testWidgets('arquivo acima de 15 MB é recusado no aparelho, sem guardar nada', (tester) async {
    final laudos = await _pump(tester, pick: () async => _pdf(size: SoilRepository.maxBytes + 1));
    await tester.tap(find.text('Enviar laudo'));
    await settleDb(tester);
    expect(find.textContaining('passa de 15 MB'), findsOneWidget);
    expect(await tester.runAsync(laudos.local.outbox), isEmpty);
  });

  testWidgets('arquivo sem a assinatura %PDF é recusado, mesmo com nome .pdf', (tester) async {
    await _pump(
      tester,
      pick: () async => PickedPdf(name: 'falso.pdf', bytes: Uint8List.fromList(List.filled(40, 1))),
    );
    await tester.tap(find.text('Enviar laudo'));
    await settleDb(tester);
    expect(find.textContaining('não é um PDF válido'), findsOneWidget);
  });

  testWidgets('cancelar o seletor não faz nada', (tester) async {
    final laudos = await _pump(tester);
    await tester.tap(find.text('Enviar laudo'));
    await settleDb(tester);
    expect(await tester.runAsync(laudos.local.outbox), isEmpty);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('recusa do servidor depois: o laudo continua na lista e a recusa fica na fila com o motivo', (tester) async {
    final laudos = await _pump(
      tester,
      pick: () async => _pdf(),
      handler: (r) => serverError(413, 'O arquivo é maior que o limite permitido.'),
    );
    await tester.tap(find.text('Enviar laudo'));
    await settleDb(tester);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Enviar laudo')).onPressed, isNotNull);
    expect(find.text('Aguardando envio'), findsOneWidget);
    final entry = (await tester.runAsync(laudos.local.outbox))!.single;
    expect(entry.state, 'blocked');
    expect(entry.lastError, 'O arquivo é maior que o limite permitido.');
  });

  testWidgets('excluir pede confirmação; só depois do sim sai da lista e o DELETE sobe', (tester) async {
    final laudos = await _pump(
      tester,
      analyses: [_analysis(5, 'EXTRACTED', name: 'antigo.pdf')],
      handler: (r) => FakeReply(204),
    );
    await tester.tap(find.text('Excluir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await settleDb(tester);
    expect(laudos.backend.where('DELETE', '/soil-analyses/5'), isEmpty);
    expect(find.text('antigo.pdf'), findsOneWidget);

    await tester.tap(find.text('Excluir'));
    await tester.pumpAndSettle();
    expect(find.textContaining('apaga o PDF e a leitura dele'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Excluir laudo'));
    await settleDb(tester);
    expect(laudos.backend.where('DELETE', '/soil-analyses/5'), hasLength(1));
    expect(find.text('Nenhum laudo enviado'), findsOneWidget);
  });

  testWidgets('tocar no laudo baixa o PDF e abre no visor do app', (tester) async {
    final laudos = await _pump(
      tester,
      analyses: [_analysis(5, 'EXTRACTED', name: 'antigo.pdf')],
      handler: (r) => FakeReply(200, {}),
    );
    laudos.backend.bytesFor = (r) => r.path.startsWith('/soil-analyses/pdf/') ? Uint8List.fromList([1, 2, 3, 4, 5]) : null;
    await tester.tap(find.text('antigo.pdf'));
    await settleDb(tester);
    expect(laudos.backend.where('GET', '/soil-analyses/pdf/analises-solo/3/5.pdf'), hasLength(1));
    expect(find.byType(PdfViewerPage), findsOneWidget);
    expect(find.text('visor: antigo.pdf, 5 bytes'), findsOneWidget);
    expect(find.byTooltip('Compartilhar PDF'), findsOneWidget);
  });

  testWidgets('PDF nunca baixado e sem sinal: mensagem clara com tentar de novo', (tester) async {
    await _pump(tester, analyses: [_analysis(5, 'EXTRACTED', name: 'antigo.pdf')]);
    await tester.tap(find.text('antigo.pdf'));
    await settleDb(tester);
    expect(find.textContaining('ainda não foi baixado neste aparelho e não há sinal'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsOneWidget);
  });

  testWidgets('PDF escolhido e ainda não enviado abre sem sinal', (tester) async {
    await _pump(tester, pick: () async => _pdf(name: 'novo.pdf', size: 12));
    await tester.tap(find.text('Enviar laudo'));
    await settleDb(tester);
    await tester.tap(find.text('novo.pdf'));
    await settleDb(tester);
    expect(find.text('visor: novo.pdf, 12 bytes'), findsOneWidget);
  });

  testWidgets('lista paginada: 20 por vez, total escrito e carregar mais pede a página seguinte', (tester) async {
    await _pump(tester, analyses: [
      for (var i = 1; i <= 25; i++) {..._analysis(i, 'EXTRACTED', name: 'l$i.pdf'), 'createdAt': '2026-10-${(i % 28 + 1).toString().padLeft(2, '0')}T10:00:00'},
    ]);
    expect(find.text('Mostrando 1–20 de 25'), findsOneWidget);
    await tester.ensureVisible(find.text('Carregar mais'));
    await tester.tap(find.text('Carregar mais'));
    await settleDb(tester);
    expect(find.text('Mostrando 1–25 de 25'), findsOneWidget);
    expect(find.text('Carregar mais'), findsNothing);
  });

  testWidgets('laudo que muda no banco (leitura concluída pela sincronização) atualiza a lista sozinha', (tester) async {
    final laudos = await _pump(tester, analyses: [_analysis(5, 'PENDING', name: 'lendo.pdf')]);
    expect(find.text('Leitura: lendo'), findsOneWidget);
    await tester.runAsync(() async {
      await laudos.local.db.customStatement(
        "UPDATE local_records SET data_json = replace(data_json, 'PENDING', 'EXTRACTED') WHERE entity = 'soil-analyses'",
      );
      laudos.local.db.markTablesUpdated({laudos.local.db.localRecords});
    });
    await settleDb(tester);
    expect(find.text('Leitura: a revisar'), findsOneWidget);
  });

  testWidgets('ponto de entrada da calculadora aparece quando a ficha o liga', (tester) async {
    var opened = 0;
    await _pump(tester, onOpenCalculator: () => opened++);
    await tester.tap(find.text('Calculadora do talhão'));
    expect(opened, 1);
  });

  testWidgets('sem o ponto de entrada, o botão da calculadora não aparece', (tester) async {
    await _pump(tester);
    expect(find.text('Calculadora do talhão'), findsNothing);
  });

  for (final w in [320.0, 390.0, 1024.0]) {
    testWidgets('nome de arquivo enorme em $w px não estoura', (tester) async {
      await _pump(
        tester,
        width: w,
        analyses: [
          _analysis(1, 'EXTRACTED', name: 'Laudo_de_analise_de_solo_Laboratorio_Agropecuario_Santa_Maria_do_Rio_Preto_Grande_do_Sul_amostra_0-20_e_20-40_cm_2026_versao_final_revisada.pdf'),
        ],
      );
      expect(tester.takeException(), isNull);
    });
  }
}

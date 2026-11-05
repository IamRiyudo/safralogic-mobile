import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/pdf/pdf_viewer_page.dart';
import 'package:safralogic_mobile/features/soil/pick_pdf.dart';
import 'package:safralogic_mobile/features/soil/soil_repository.dart';
import 'package:safralogic_mobile/features/soil/soil_tab.dart';

import 'support/fake_backend.dart';
import 'support/onda4_support.dart';

Map<String, Object?> _analysis(int id, String? status, {String name = 'laudo.pdf'}) => {
  'id': id,
  'fieldId': 3,
  'fileName': name,
  'objectKey': 'analises-solo/3/$id.pdf',
  'extractionStatus': status,
  'labName': null,
  'createdAt': '2026-10-20T10:00:00',
};

Map<String, Object?> _page(List<Map<String, Object?>> items, {int number = 0, int total = -1, int pages = 1}) => {
  'content': items,
  'page': {'number': number, 'size': 20, 'totalElements': total < 0 ? items.length : total, 'totalPages': pages},
};

PickedPdf _pdf({String name = 'laudo.pdf', int size = 100}) =>
    PickedPdf(name: name, bytes: Uint8List(size)..setAll(0, [0x25, 0x50, 0x44, 0x46]));

Future<SpyBackend> _pump(
  WidgetTester tester, {
  required SpyHandler handler,
  Uint8List? pdf,
  PickPdf? pick,
  double width = 390,
  VoidCallback? onOpenCalculator,
}) async {
  final backend = SpyBackend(handler, bytesFor: (r) => r.path.startsWith('/soil-analyses/pdf/') ? pdf : null);
  await pumpPage(
    tester,
    SoilTab(
      fieldId: 3,
      repository: SoilRepository(dioOn(backend)),
      pickPdf: pick ?? () async => null,
      pdfViewerBuilder: (context, bytes, name) => Text('visor: $name, ${bytes.length} bytes'),
      onOpenCalculator: onOpenCalculator,
    ),
    width: width,
  );
  await tester.pumpAndSettle();
  return backend;
}

FakeReply _list(SpyRequest r, List<Map<String, Object?>> items) =>
    r.method == 'GET' && r.path == '/fields/3/soil-analyses' ? FakeReply(200, _page(items)) : FakeReply(200, {});

void main() {
  testWidgets('lista vazia explica o que enviar e pede página 0 de 20, mais recentes primeiro', (tester) async {
    final backend = await _pump(tester, handler: (r) => _list(r, []));
    expect(find.text('Nenhum laudo enviado'), findsOneWidget);
    final first = backend.requests.first;
    expect(first.path, '/fields/3/soil-analyses');
    expect(first.query, {'page': 0, 'size': 20, 'sort': 'createdAt,desc'});
  });

  testWidgets('cada laudo mostra a leitura em texto e só o lido tem diagnóstico', (tester) async {
    await _pump(
      tester,
      handler: (r) => _list(r, [
        _analysis(1, 'EXTRACTED', name: 'a.pdf'),
        _analysis(2, 'REVIEWED', name: 'b.pdf'),
        _analysis(3, 'FAILED', name: 'c.pdf'),
        _analysis(4, 'PENDING', name: 'd.pdf'),
      ]),
    );
    expect(find.text('Leitura: a revisar'), findsOneWidget);
    expect(find.text('Leitura: revisada'), findsOneWidget);
    expect(find.text('Leitura: não lida'), findsOneWidget);
    expect(find.text('Leitura: lendo'), findsOneWidget);
    expect(find.text('Gerar diagnóstico'), findsNWidgets(2));
    expect(find.text('A leitura automática falhou. O PDF continua disponível.'), findsOneWidget);
    expect(find.text('Enviado em 20/10/2026'), findsNWidgets(4));
  });

  testWidgets('enviar laudo manda o PDF em multipart com tipo application/pdf e recarrega a lista', (tester) async {
    var sent = false;
    final backend = await _pump(
      tester,
      pick: () async => _pdf(name: 'solo-2026.pdf'),
      handler: (r) {
        if (r.method == 'POST') {
          sent = true;
          return FakeReply(201, _analysis(9, 'PENDING', name: 'solo-2026.pdf'));
        }
        return _list(r, sent ? [_analysis(9, 'PENDING', name: 'solo-2026.pdf')] : []);
      },
    );
    await tester.tap(find.text('Enviar laudo'));
    await tester.pumpAndSettle();

    final post = backend.where('POST', '/fields/3/soil-analyses').single;
    final file = post.form.files.single;
    expect(file.key, 'file');
    expect(file.value.filename, 'solo-2026.pdf');
    expect(file.value.contentType.toString(), 'application/pdf');
    expect(backend.where('GET', '/fields/3/soil-analyses'), hasLength(2));
    expect(find.text('Laudo enviado'), findsOneWidget);
    expect(find.text('solo-2026.pdf'), findsNWidgets(2)); // linha da lista e descrição do aviso
  });

  testWidgets('arquivo que não é PDF é recusado no aparelho, sem chamar a API', (tester) async {
    final backend = await _pump(tester, pick: () async => _pdf(name: 'foto-do-laudo.jpg'), handler: (r) => _list(r, []));
    await tester.tap(find.text('Enviar laudo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Esse arquivo não é PDF'), findsOneWidget);
    expect(backend.where('POST', '/fields/3/soil-analyses'), isEmpty);
  });

  testWidgets('arquivo acima de 15 MB é recusado no aparelho, sem chamar a API', (tester) async {
    final backend = await _pump(
      tester,
      pick: () async => _pdf(size: SoilRepository.maxBytes + 1),
      handler: (r) => _list(r, []),
    );
    await tester.tap(find.text('Enviar laudo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('passa de 15 MB'), findsOneWidget);
    expect(backend.where('POST', '/fields/3/soil-analyses'), isEmpty);
  });

  testWidgets('cancelar o seletor não faz nada', (tester) async {
    final backend = await _pump(tester, handler: (r) => _list(r, []));
    await tester.tap(find.text('Enviar laudo'));
    await tester.pumpAndSettle();
    expect(backend.where('POST', '/fields/3/soil-analyses'), isEmpty);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('413 do servidor mostra a mensagem dele (messages[0]) e libera enviar de novo', (tester) async {
    await _pump(
      tester,
      pick: () async => _pdf(),
      handler: (r) => r.method == 'POST'
          ? serverError(413, 'O arquivo é maior que o limite permitido.')
          : _list(r, []),
    );
    await tester.tap(find.text('Enviar laudo'));
    await tester.pumpAndSettle();
    expect(find.text('O arquivo é maior que o limite permitido.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Enviar laudo')).onPressed, isNotNull);
  });

  testWidgets('excluir pede confirmação; só depois do sim chama DELETE e recarrega', (tester) async {
    var gone = false;
    final backend = await _pump(
      tester,
      handler: (r) {
        if (r.method == 'DELETE') {
          gone = true;
          return FakeReply(204);
        }
        return _list(r, gone ? [] : [_analysis(5, 'EXTRACTED', name: 'antigo.pdf')]);
      },
    );
    await tester.tap(find.text('Excluir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(backend.where('DELETE', '/soil-analyses/5'), isEmpty);

    await tester.tap(find.text('Excluir'));
    await tester.pumpAndSettle();
    expect(find.textContaining('apaga o PDF e a leitura dele'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Excluir laudo'));
    await tester.pumpAndSettle();
    expect(backend.where('DELETE', '/soil-analyses/5'), hasLength(1));
    expect(find.text('Nenhum laudo enviado'), findsOneWidget);
  });

  testWidgets('tocar no laudo baixa o PDF pela API e abre no visor do app', (tester) async {
    final backend = await _pump(
      tester,
      pdf: Uint8List.fromList([1, 2, 3, 4, 5]),
      handler: (r) => _list(r, [_analysis(5, 'EXTRACTED', name: 'antigo.pdf')]),
    );
    await tester.tap(find.text('antigo.pdf'));
    await tester.pumpAndSettle();
    expect(backend.where('GET', '/soil-analyses/pdf/analises-solo/3/5.pdf'), hasLength(1));
    expect(find.byType(PdfViewerPage), findsOneWidget);
    expect(find.text('visor: antigo.pdf, 5 bytes'), findsOneWidget);
    expect(find.byTooltip('Compartilhar PDF'), findsOneWidget);
  });

  testWidgets('falha ao baixar o PDF mostra erro com tentar de novo', (tester) async {
    await _pump(
      tester,
      pdf: null,
      handler: (r) => r.path.startsWith('/soil-analyses/pdf/')
          ? serverError(404, 'Arquivo não encontrado')
          : _list(r, [_analysis(5, 'EXTRACTED', name: 'antigo.pdf')]),
    );
    await tester.tap(find.text('antigo.pdf'));
    await tester.pumpAndSettle();
    expect(find.text('Arquivo não encontrado'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsOneWidget);
  });

  testWidgets('lista paginada: 20 por vez, total escrito e carregar mais pede a página seguinte', (tester) async {
    final backend = await _pump(
      tester,
      handler: (r) {
        final page = (r.query['page'] as int?) ?? 0;
        final items = [for (var i = 0; i < (page == 0 ? 20 : 5); i++) _analysis(page * 20 + i + 1, 'EXTRACTED', name: 'l${page * 20 + i + 1}.pdf')];
        return FakeReply(200, _page(items, number: page, total: 25, pages: 2));
      },
    );
    expect(find.text('Mostrando 1–20 de 25'), findsOneWidget);
    await tester.ensureVisible(find.text('Carregar mais'));
    await tester.tap(find.text('Carregar mais'));
    await tester.pumpAndSettle();
    expect(backend.requests.map((r) => r.query['page']), [0, 1]);
    expect(find.text('Mostrando 1–25 de 25'), findsOneWidget);
    expect(find.text('Carregar mais'), findsNothing);
  });

  testWidgets('erro ao listar mostra o aviso com tentar de novo', (tester) async {
    await _pump(tester, handler: (_) => serverError(500, 'Falha no servidor'));
    expect(find.text('Falha no servidor'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsOneWidget);
  });

  testWidgets('ponto de entrada da calculadora só aparece quando a ficha o liga', (tester) async {
    var opened = 0;
    await _pump(tester, handler: (r) => _list(r, []), onOpenCalculator: () => opened++);
    await tester.tap(find.text('Calculadora do talhão'));
    expect(opened, 1);
    await _pump(tester, handler: (r) => _list(r, []));
    expect(find.text('Calculadora do talhão'), findsNothing);
  });

  for (final w in [320.0, 390.0, 1024.0]) {
    testWidgets('nome de arquivo enorme em $w px não estoura', (tester) async {
      await _pump(
        tester,
        width: w,
        handler: (r) => _list(r, [
          _analysis(1, 'EXTRACTED', name: 'Laudo_de_analise_de_solo_Laboratorio_Agropecuario_Santa_Maria_do_Rio_Preto_Grande_do_Sul_amostra_0-20_e_20-40_cm_2026_versao_final_revisada.pdf'),
        ]),
      );
      expect(tester.takeException(), isNull);
    });
  }
}

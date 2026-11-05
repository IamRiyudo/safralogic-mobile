import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/reports/generate_report_page.dart';
import 'package:safralogic_mobile/features/reports/report_models.dart';
import 'package:safralogic_mobile/features/reports/report_pdf_page.dart';
import 'package:safralogic_mobile/features/reports/reports_page.dart';
import 'package:safralogic_mobile/features/reports/reports_repository.dart';
import 'package:safralogic_mobile/features/reports/send_report_page.dart';

import 'reports_repository_test.dart' show reportJson, pageJson;
import 'support/fake_backend.dart';
import 'support/onda7_support.dart';

/// Repositório com o PDF e o produtor trocados, para não tocar no disco.
class _TestRepo extends ReportsRepository {
  _TestRepo(Dio dio, {this.producer, this.pdfFails = false}) : super(dio: dio);

  final ProducerContact? producer;
  bool pdfFails;
  int downloads = 0;

  @override
  Future<File> downloadPdf(Report report) async {
    downloads++;
    if (pdfFails) {
      throw DioException(requestOptions: RequestOptions(), type: DioExceptionType.connectionError);
    }
    return File('/tmp/relatorio-${report.id}.pdf');
  }

  @override
  Future<ProducerContact?> producerOfFarm(int farmId) async => producer;
}

class _Shared {
  File? file;
  String? text;
  String? subject;
  int calls = 0;

  Future<void> call({required File file, String? text, String? subject, Rect? origin}) async {
    this.file = file;
    this.text = text;
    this.subject = subject;
    calls++;
  }
}

Widget _pdfStub(BuildContext context, File file) => Text('PDF aberto: ${file.path}');

/// Deixa abrir folhas, diálogos e telas sem `pumpAndSettle`, que não termina
/// com o esqueleto pulsando.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// Rola a lista até o item ficar na tela (a lista monta itens além da borda).
Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 400, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(finder);
  await tester.pump();
}

QueryBackend _backend({
  List<Map<String, dynamic>>? items,
  int? total,
  FakeReply Function(QueryRequest)? other,
}) {
  final list = items ?? [reportJson(1), reportJson(2, useAi: true, type: 'management')];
  return QueryBackend((r) {
    if (r.path == '/reports/paged') {
      return FakeReply(200, pageJson(list, page: (r.query['page'] as int?) ?? 0, total: total ?? list.length));
    }
    if (r.path == '/fields/3/cycles') {
      return FakeReply(200, [
        {'id': 11, 'name': 'Soja 2025/26', 'status': 'ACTIVE'},
        {'id': 10, 'name': 'Milho 2025', 'status': 'COMPLETED'},
      ]);
    }
    return other?.call(r) ?? FakeReply(404);
  });
}

void main() {
  group('lista', () {
    for (final w in [320.0, 390.0, 1024.0]) {
      testWidgets('mostra relatórios, talhão, fazenda e selo escrito em $w px', (tester) async {
        final backend = _backend(items: [
          reportJson(1),
          reportJson(2, farmId: 2, fieldId: 5, useAi: true, type: 'full-season'),
        ]);
        await pumpInScope(
          tester,
          ReportsPage(repository: _TestRepo(dioFor(backend))),
          width: w,
        );
        await _settle(tester);

        expect(find.text('Documentação e relatórios'), findsOneWidget);
        expect(find.text('2 relatórios gerados'), findsOneWidget);
        expect(find.text('Relatório de Visita Técnica'), findsOneWidget);
        expect(find.text('Relatório de Safra Completa'), findsOneWidget);
        expect(find.textContaining('Talhão 1, Fazenda Boa Vista'), findsOneWidget);
        expect(find.textContaining('lado esquerdo da estrada principal'), findsOneWidget);
        expect(find.text('Com síntese da IA'), findsOneWidget);
        expect(find.text('Mostrando 1–2 de 2'), findsOneWidget);
        expect(find.text('Carregar mais'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('sem relatório: estado vazio com a próxima ação', (tester) async {
      final backend = _backend(items: const []);
      await pumpInScope(tester, ReportsPage(repository: _TestRepo(dioFor(backend))));
      await _settle(tester);

      expect(find.text('Nenhum relatório gerado ainda'), findsNWidgets(2)); // subtítulo e vazio
      expect(find.text('Gerar o primeiro'), findsOneWidget);
    });

    testWidgets('sem sinal: erro escrito na tela e "Tentar de novo" recupera', (tester) async {
      var online = false;
      final backend = QueryBackend((r) {
        if (!online) throw StateError('offline');
        return FakeReply(200, pageJson([reportJson(1)]));
      });
      await pumpInScope(tester, ReportsPage(repository: _TestRepo(dioFor(backend))));
      await _settle(tester);

      expect(find.textContaining('Sem sinal com o servidor'), findsOneWidget);
      online = true;
      await tester.tap(find.text('Tentar de novo'));
      await _settle(tester);

      expect(find.textContaining('Sem sinal'), findsNothing);
      expect(find.text('Relatório de Visita Técnica'), findsOneWidget);
    });

    testWidgets('lista de 45: 20 por página e "Carregar mais" acrescenta a seguinte', (tester) async {
      final backend = QueryBackend((r) {
        final page = r.query['page'] as int;
        final count = page == 2 ? 5 : 20;
        return FakeReply(
          200,
          pageJson(
            [for (var i = 0; i < count; i++) reportJson(page * 20 + i + 1)],
            page: page,
            total: 45,
            last: page == 2,
          ),
        );
      });
      await pumpInScope(tester, ReportsPage(repository: _TestRepo(dioFor(backend))));
      await _settle(tester);

      expect(find.text('45 relatórios gerados'), findsOneWidget);
      await _reveal(tester, find.text('Carregar mais'));
      expect(find.text('Mostrando 1–20 de 45'), findsOneWidget);

      await tester.tap(find.text('Carregar mais'));
      await _settle(tester);

      expect(backend.last.query, {'page': 1, 'size': 20});
      await _reveal(tester, find.textContaining('Mostrando 1–40'));
      expect(find.text('Mostrando 1–40 de 45'), findsOneWidget);
    });

    testWidgets('falha na página seguinte mantém o que já carregou e oferece nova tentativa', (tester) async {
      var failSecond = true;
      final backend = QueryBackend((r) {
        final page = r.query['page'] as int;
        if (page == 1 && failSecond) return FakeReply(500, {'message': 'Banco indisponível'});
        return FakeReply(
          200,
          pageJson([for (var i = 0; i < 20; i++) reportJson(page * 20 + i + 1)], page: page, total: 40, last: page == 1),
        );
      });
      await pumpInScope(tester, ReportsPage(repository: _TestRepo(dioFor(backend))));
      await _settle(tester);
      await _reveal(tester, find.text('Carregar mais'));
      await tester.tap(find.text('Carregar mais'));
      await _settle(tester);

      await _reveal(tester, find.text('Banco indisponível'));
      expect(find.text('Mostrando 1–20 de 40'), findsOneWidget);
      failSecond = false;
      await tester.tap(find.text('Tentar de novo'));
      await _settle(tester);
      await _reveal(tester, find.textContaining('Mostrando 1–40'));
      expect(find.text('Mostrando 1–40 de 40'), findsOneWidget);
    });

    testWidgets('toque na linha abre Ver PDF e Enviar; Ver PDF baixa e mostra o visor', (tester) async {
      final repo = _TestRepo(dioFor(_backend()));
      await pumpInScope(tester, ReportsPage(repository: repo, viewerBuilder: _pdfStub));
      await _settle(tester);

      await tester.tap(find.text('Relatório de Visita Técnica'));
      await _settle(tester);
      expect(find.text('Ver PDF'), findsOneWidget);
      expect(find.text('Enviar ao produtor'), findsOneWidget);

      await tester.tap(find.text('Ver PDF'));
      await _settle(tester);

      expect(repo.downloads, 1);
      expect(find.text('PDF aberto: /tmp/relatorio-1.pdf'), findsOneWidget);
    });
  });

  group('gerar', () {
    Future<QueryBackend> openGenerate(WidgetTester tester, {double width = 390, FakeReply Function(QueryRequest)? other}) async {
      final backend = _backend(other: other);
      await pumpInScope(tester, ReportsPage(repository: _TestRepo(dioFor(backend))), width: width);
      await _settle(tester);
      await tester.tap(find.text('Gerar relatório'));
      await _settle(tester);
      return backend;
    }

    Future<void> choose(WidgetTester tester, String boxText, String option) async {
      await tester.tap(find.text(boxText));
      await _settle(tester);
      await tester.tap(find.text(option));
      await _settle(tester);
    }

    testWidgets('sem escolher fazenda e talhão: erro escrito, nenhum pedido', (tester) async {
      final backend = await openGenerate(tester);

      await tester.tap(find.text('Gerar PDF'));
      await _settle(tester);

      expect(find.text('Escolha a fazenda.'), findsOneWidget);
      expect(find.text('Escolha o talhão do relatório.'), findsOneWidget);
      expect(backend.where('POST', '/reports/generate'), isEmpty);
    });

    testWidgets('fluxo completo: cascata, progresso honesto, sucesso e lista atualizada', (tester) async {
      final backend = await openGenerate(
        tester,
        other: (r) => r.path == '/reports/generate'
            ? FakeReply(201, reportJson(3, type: 'management', useAi: true))
            : FakeReply(404),
      );

      expect(find.text('Escolha o talhão antes'), findsOneWidget);
      await choose(tester, 'Selecione', 'Fazenda Boa Vista');
      await choose(tester, 'Selecione', 'Talhão 1');
      expect(backend.where('GET', '/fields/3/cycles'), hasLength(1));
      expect(find.text('Nenhuma (opcional)'), findsOneWidget);
      await choose(tester, 'Nenhuma (opcional)', 'Soja 2025/26');
      await choose(tester, 'Relatório de Visita Técnica', 'Relatório de Manejo');
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Voltar em 15 dias');

      backend.gate = Completer<void>();
      await tester.tap(find.text('Gerar PDF'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      expect(find.text('Gerando o relatório'), findsOneWidget);
      expect(find.text('Com a síntese da IA pode levar até 5 minutos.'), findsOneWidget);
      expect(find.textContaining('Precisa de sinal durante toda a geração'), findsOneWidget);
      expect(find.text('Esperando há 0:03'), findsOneWidget);
      expect(find.text('Gerar PDF'), findsNothing);
      expect(backend.last.body, {
        'farmId': 1,
        'fieldIds': [3],
        'cycleId': 11,
        'type': 'management',
        'useAi': true,
        'observation': 'Voltar em 15 dias',
      });

      final before = backend.where('GET', '/reports/paged').length;
      backend.gate!.complete();
      await _settle(tester);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Relatório gerado'), findsOneWidget);
      expect(backend.where('GET', '/reports/paged').length, before + 1);
    });

    testWidgets('cancelar a espera pergunta, interrompe e avisa que o relatório pode aparecer na lista', (tester) async {
      final backend = await openGenerate(tester);
      await choose(tester, 'Selecione', 'Fazenda Boa Vista');
      await choose(tester, 'Selecione', 'Talhão 2');

      backend.gate = Completer<void>();
      await tester.tap(find.text('Gerar PDF'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Sem a síntese da IA costuma levar poucos segundos.'), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await _settle(tester);
      expect(find.text('Cancelar a geração?'), findsOneWidget);
      await tester.tap(find.text('Cancelar geração'));
      await _settle(tester);

      expect(find.textContaining('Espera cancelada'), findsOneWidget);
      expect(find.text('Gerar PDF'), findsOneWidget);
    });

    testWidgets('"Continuar esperando" mantém a geração', (tester) async {
      final backend = await openGenerate(tester);
      await choose(tester, 'Selecione', 'Fazenda Boa Vista');
      await choose(tester, 'Selecione', 'Talhão 2');
      backend.gate = Completer<void>();
      await tester.tap(find.text('Gerar PDF'));
      await tester.pump(const Duration(seconds: 1));

      await tester.tap(find.text('Cancelar'));
      await _settle(tester);
      await tester.tap(find.text('Continuar esperando'));
      await _settle(tester);

      expect(find.text('Gerando o relatório'), findsOneWidget);
      backend.gate!.complete();
      await _settle(tester);
      expect(find.text('Gerar PDF'), findsOneWidget); // o servidor respondeu 404 e a tela voltou
    });

    testWidgets('cair o sinal durante a geração: texto de rede e aviso para conferir a lista', (tester) async {
      final backend = await openGenerate(
        tester,
        other: (r) => r.path == '/reports/generate' ? throw StateError('offline') : FakeReply(404),
      );
      await choose(tester, 'Selecione', 'Fazenda Boa Vista');
      await choose(tester, 'Selecione', 'Talhão 2');

      await tester.tap(find.text('Gerar PDF'));
      await _settle(tester);

      expect(backend.where('POST', '/reports/generate'), hasLength(1));
      expect(find.textContaining('Sem sinal com o servidor'), findsOneWidget);
      expect(find.textContaining('confira a lista antes de gerar de novo'), findsOneWidget);
      expect(find.text('Gerar PDF'), findsOneWidget);
    });

    testWidgets('erro do servidor mostra a mensagem dele', (tester) async {
      await openGenerate(
        tester,
        other: (r) => r.path == '/reports/generate'
            ? FakeReply(400, {'message': 'O talhão não tem visitas no período.'})
            : FakeReply(404),
      );
      await tester.tap(find.text('Selecione'));
      await _settle(tester);
      await tester.tap(find.text('Fazenda Boa Vista'));
      await _settle(tester);
      await tester.tap(find.text('Selecione'));
      await _settle(tester);
      await tester.tap(find.text('Talhão 2'));
      await _settle(tester);

      await tester.tap(find.text('Gerar PDF'));
      await _settle(tester);

      expect(find.text('O talhão não tem visitas no período.'), findsOneWidget);
    });

    for (final w in [320.0, 390.0, 1024.0]) {
      testWidgets('formulário com fazenda e talhão de pior caso em $w px, sem estouro', (tester) async {
        final backend = await openGenerate(tester, width: w);
        await choose(tester, 'Selecione', 'Fazenda Santa Maria do Rio Preto Grande do Sul Agropecuária e Participações');
        await choose(tester, 'Selecione',
            'Talhão da Várzea Baixa junto ao Córrego Água Fria, lado esquerdo da estrada principal');
        backend.gate = Completer<void>();
        await tester.tap(find.text('Gerar PDF'));
        await tester.pump(const Duration(seconds: 1));

        expect(tester.takeException(), isNull);
        expect(find.text('Gerando o relatório'), findsOneWidget);
      });
    }
  });

  group('PDF', () {
    final report = Report.fromJson(reportJson(7));

    testWidgets('baixa, abre o visor e compartilha o arquivo', (tester) async {
      final repo = _TestRepo(dioFor(_backend()));
      final shared = _Shared();
      await pumpInScope(
        tester,
        ReportPdfPage(report: report, repository: repo, viewerBuilder: _pdfStub, share: shared.call),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('PDF aberto: /tmp/relatorio-7.pdf'), findsOneWidget);
      await tester.tap(find.byTooltip('Compartilhar PDF'));
      await tester.pump();

      expect(shared.calls, 1);
      expect(shared.file!.path, '/tmp/relatorio-7.pdf');
      expect(shared.subject, 'Relatório de Visita Técnica');
    });

    testWidgets('sem sinal: erro escrito e "Tentar de novo" abre o PDF', (tester) async {
      final repo = _TestRepo(dioFor(_backend()), pdfFails: true);
      await pumpInScope(
        tester,
        ReportPdfPage(report: report, repository: repo, viewerBuilder: _pdfStub),
      );
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('Sem sinal com o servidor'), findsOneWidget);
      expect(find.byTooltip('Compartilhar PDF'), findsNothing);

      repo.pdfFails = false;
      await tester.tap(find.text('Tentar de novo'));
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('PDF aberto'), findsOneWidget);
      expect(repo.downloads, 2);
    });
  });

  group('enviar', () {
    final report = Report.fromJson(reportJson(7));

    testWidgets('mensagem sai com o nome do produtor, contato à vista e PDF anexado ao compartilhar', (tester) async {
      final shared = _Shared();
      final repo = _TestRepo(
        dioFor(_backend()),
        producer: const ProducerContact(name: 'João Pereira', whatsapp: '62999990000', email: 'joao@exemplo.com'),
      );
      await pumpInScope(
        tester,
        SendReportPage(report: report, repository: repo, fieldName: 'Talhão 1', share: shared.call),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('62999990000'), findsOneWidget);
      expect(find.text('joao@exemplo.com'), findsOneWidget);
      expect(
        find.text('Olá, João Pereira! Segue o relatório de visita técnica do talhão Talhão 1. Qualquer dúvida, estou à disposição.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Compartilhar PDF e mensagem'));
      await tester.pump();
      await tester.pump();

      expect(shared.calls, 1);
      expect(shared.file!.path, '/tmp/relatorio-7.pdf');
      expect(shared.text, startsWith('Olá, João Pereira!'));
      expect(shared.subject, 'Relatório de Visita Técnica - Talhão 1');
    });

    testWidgets('produtor não encontrado: aviso e mensagem genérica, o envio continua possível', (tester) async {
      final shared = _Shared();
      await pumpInScope(
        tester,
        SendReportPage(
          report: report,
          repository: _TestRepo(dioFor(_backend())),
          fieldName: 'Talhão 1',
          share: shared.call,
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('Não achamos o contato do produtor'), findsOneWidget);
      await tester.tap(find.text('Compartilhar PDF e mensagem'));
      await tester.pump();
      await tester.pump();
      expect(shared.text, startsWith('Olá! Segue'));
    });

    testWidgets('PDF que não baixa: erro na tela e nada é compartilhado', (tester) async {
      final shared = _Shared();
      await pumpInScope(
        tester,
        SendReportPage(
          report: report,
          repository: _TestRepo(dioFor(_backend()), pdfFails: true),
          fieldName: 'Talhão 1',
          share: shared.call,
        ),
      );
      await tester.pump();
      await tester.pump();

      await tester.tap(find.text('Compartilhar PDF e mensagem'));
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('Sem sinal com o servidor'), findsOneWidget);
      expect(shared.calls, 0);
    });

    for (final w in [320.0, 1024.0]) {
      testWidgets('tela de envio em $w px, sem estouro', (tester) async {
        await pumpInScope(
          tester,
          SendReportPage(
            report: report,
            repository: _TestRepo(dioFor(_backend()), producer: const ProducerContact(name: 'Produtor com nome muito comprido para testar quebra de linha na tela')),
            fieldName: 'Talhão da Várzea Baixa junto ao Córrego Água Fria, lado esquerdo da estrada principal',
          ),
          width: w,
        );
        await tester.pump();
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('GenerateReportPage sozinha cabe em 320 px', (tester) async {
    await pumpInScope(tester, GenerateReportPage(repository: _TestRepo(dioFor(_backend()))), width: 320);
    expect(tester.takeException(), isNull);
    expect(find.text('Fazenda'), findsOneWidget);
  });
}

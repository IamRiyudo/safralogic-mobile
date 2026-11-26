import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/features/reports/generate_report_page.dart';
import 'package:safralogic_mobile/features/reports/report_models.dart';
import 'package:safralogic_mobile/features/reports/report_pdf_page.dart';
import 'package:safralogic_mobile/features/reports/reports_page.dart';
import 'package:safralogic_mobile/features/reports/reports_repository.dart';
import 'package:safralogic_mobile/features/reports/send_report_page.dart';

import 'reports_repository_test.dart' show reportJson;
import 'support/biblioteca_support.dart';
import 'support/fake_backend.dart';
import 'support/local_support.dart';
import 'support/onda7_support.dart' show dioFor, sampleSnapshot;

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

Widget _pdfStub(BuildContext context, File file) => Text('PDF aberto: ${file.path.split('/').last}');

/// Deixa abrir folhas, diálogos e telas sem `pumpAndSettle`, que não termina
/// com o esqueleto pulsando.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// Deixa o disco responder: cada passo de arquivo termina fora do relógio do teste
/// e a continuação só roda no quadro seguinte.
Future<void> _io(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 400, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(finder);
  await tester.pump();
}

class _Env {
  _Env(this.local, this.tmp, this.repo, this.agenda);
  final TestLocal local;
  final Directory tmp;
  final ReportsRepository repo;
  final StubAgenda agenda;

  /// PDF já baixado deste relatório.
  void cache(int id) => File('${tmp.path}/relatorios/$id.pdf')
    ..createSync(recursive: true)
    ..writeAsStringSync('%PDF-1.4');
}

Future<_Env> _env(
  WidgetTester tester, {
  List<Map<String, dynamic>> reports = const [],
  Dio? dio,
}) async {
  final local = TestLocal();
  addTearDown(local.close);
  final tmp = Directory.systemTemp.createTempSync('relatorios_pages');
  addTearDown(() => tmp.deleteSync(recursive: true));
  await tester.runAsync(() async {
    await seedFarmTree(local);
    for (final r in reports) {
      await seedIndexed(local, 'reports', r);
    }
  });
  final snapshot = sampleSnapshot();
  final repo = ReportsRepository(
    local: local.data,
    dio: dio ?? dioFor(FakeBackend.offline()),
    cacheDir: () async => tmp,
  );
  return _Env(local, tmp, repo, StubAgenda(farms: snapshot.farms, fields: snapshot.fields));
}

Future<List<Map<String, dynamic>>> _requests(WidgetTester tester, TestLocal local) async {
  final entries = (await tester.runAsync(local.outbox))!;
  return [for (final e in entries) jsonDecode(e.payloadJson) as Map<String, dynamic>];
}

void main() {
  group('lista', () {
    for (final w in [320.0, 390.0, 1024.0]) {
      testWidgets('mostra relatórios, talhão, fazenda e selo escrito em $w px', (tester) async {
        final env = await _env(tester, reports: [
          reportJson(1),
          reportJson(2, farmId: 2, fieldId: 5, useAi: true, type: 'full-season', at: '2026-11-04T10:00:00'),
        ]);
        await pumpWithLocal(tester, ReportsPage(repository: env.repo), env.local, width: w, agenda: env.agenda);
        await _settle(tester);

        expect(find.text('Documentação e relatórios'), findsOneWidget);
        expect(find.text('2 relatórios gerados'), findsNothing); // sem contagem sob o título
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

    testWidgets('safra do relatório aparece pelo nome, lida do aparelho', (tester) async {
      final env = await _env(tester, reports: [reportJson(1, cycleId: 11)]);
      await pumpWithLocal(tester, ReportsPage(repository: env.repo), env.local, agenda: env.agenda);
      await _settle(tester);

      expect(find.text('Soja 2025/26'), findsOneWidget);
    });

    testWidgets('sem relatório: estado vazio com a próxima ação', (tester) async {
      final env = await _env(tester);
      await pumpWithLocal(tester, ReportsPage(repository: env.repo), env.local, agenda: env.agenda);
      await _settle(tester);

      expect(find.text('Nenhum relatório gerado ainda'), findsOneWidget); // só o estado vazio
      expect(find.text('Gerar o primeiro'), findsOneWidget);
    });

    testWidgets('sem sinal a lista abre igual, sem aviso de erro', (tester) async {
      final env = await _env(tester, reports: [reportJson(1)]);
      await pumpWithLocal(tester, ReportsPage(repository: env.repo), env.local, offline: true, agenda: env.agenda);
      await _settle(tester);

      expect(find.text('Relatório de Visita Técnica'), findsOneWidget);
      expect(find.text('Tentar de novo'), findsNothing);
    });

    testWidgets('lista de 45: 20 por página e "Carregar mais" acrescenta a seguinte', (tester) async {
      final env = await _env(tester, reports: [
        for (var i = 1; i <= 45; i++) reportJson(i, at: '2026-10-01T${(i % 24).toString().padLeft(2, '0')}:${(i ~/ 24).toString().padLeft(2, '0')}:00'),
      ]);
      await pumpWithLocal(tester, ReportsPage(repository: env.repo), env.local, agenda: env.agenda);
      await _settle(tester);

      await _reveal(tester, find.text('Carregar mais'));
      expect(find.text('Mostrando 1–20 de 45'), findsOneWidget);
      await tester.tap(find.text('Carregar mais'));
      await _settle(tester);

      await _reveal(tester, find.textContaining('Mostrando 1–40'));
      expect(find.text('Mostrando 1–40 de 45'), findsOneWidget);
    });

    testWidgets('toque na linha abre Ver PDF e Enviar; Ver PDF abre o arquivo já baixado', (tester) async {
      final env = await _env(tester, reports: [reportJson(1)]);
      env.cache(1);
      await pumpWithLocal(
        tester,
        ReportsPage(repository: env.repo, viewerBuilder: _pdfStub),
        env.local,
        offline: true,
        agenda: env.agenda,
      );
      await _settle(tester);

      await tester.tap(find.text('Relatório de Visita Técnica'));
      await _settle(tester);
      expect(find.text('Ver PDF'), findsOneWidget);
      expect(find.text('Enviar ao produtor'), findsOneWidget);

      await tester.tap(find.text('Ver PDF'));
      await _io(tester);

      expect(find.text('PDF aberto: 1.pdf'), findsOneWidget);
    });
  });

  group('situação', () {
    Future<_Env> open(WidgetTester tester, List<Map<String, dynamic>> reports, {Future<void> Function()? follow}) async {
      final env = await _env(tester, reports: reports);
      await pumpWithLocal(
        tester,
        ReportsPage(repository: env.repo, follow: follow ?? () async {}),
        env.local,
        offline: true,
        agenda: env.agenda,
      );
      await _settle(tester);
      return env;
    }

    testWidgets('selos escritos: pronto, gerando e falhou com o motivo', (tester) async {
      await open(tester, [
        reportJson(1),
        reportJson(2, status: 'GENERATING', at: '2026-11-05T15:00:00'),
        reportJson(3, status: 'FAILED', failureCode: 'SYSTEM_BUSY', at: '2026-11-05T16:00:00'),
      ]);

      expect(find.text('Pronto'), findsOneWidget);
      expect(find.text('Gerando'), findsOneWidget);
      expect(find.text('Falhou'), findsOneWidget);
      expect(find.text('O sistema estava ocupado. Peça de novo.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('em geração o toque não oferece ver nem enviar', (tester) async {
      await open(tester, [reportJson(2, status: 'GENERATING')]);

      await tester.tap(find.text('Relatório de Visita Técnica'));
      await _settle(tester);

      expect(find.text('Ver PDF'), findsNothing);
      expect(find.text('Enviar ao produtor'), findsNothing);
    });

    testWidgets('falha que repetir resolve: "Pedir de novo" põe o mesmo pedido na fila', (tester) async {
      final env = await open(tester, [reportJson(3, status: 'FAILED', failureCode: 'INTERRUPTED')]);

      await tester.tap(find.text('Relatório de Visita Técnica'));
      await _settle(tester);
      expect(find.text('Ver PDF'), findsNothing);
      await tester.tap(find.text('Pedir de novo'));
      await _io(tester);

      final requests = await _requests(tester, env.local);
      expect(requests.single['path'], '/reports/generate');
      expect(requests.single['body'], containsPair('fieldIds', [3]));
      expect(find.text('Na fila'), findsOneWidget);
    });

    testWidgets('falha dos dados não oferece pedir de novo, que falharia igual', (tester) async {
      await open(tester, [reportJson(3, status: 'FAILED', failureCode: 'GENERATION_ERROR')]);

      expect(find.text('Os dados do talhão não formaram o PDF.'), findsOneWidget);
      await tester.tap(find.text('Relatório de Visita Técnica'));
      await _settle(tester);
      expect(find.text('Pedir de novo'), findsNothing);
    });

    testWidgets('acompanha o relatório em geração, avisa quando fica pronto e para de acompanhar', (tester) async {
      var follows = 0;
      final env = await open(tester, [reportJson(2, status: 'GENERATING')], follow: () async => follows++);

      await tester.pump(const Duration(seconds: 5));
      expect(follows, 1);

      // A descida trouxe a situação nova.
      await tester.runAsync(() async {
        await (env.local.db.update(env.local.db.localRecords)
              ..where((r) => r.entity.equals('reports') & r.serverId.equals(2)))
            .write(LocalRecordsCompanion(dataJson: Value(jsonEncode(reportJson(2, status: 'READY')))));
      });
      await _io(tester);

      expect(find.text('Pronto'), findsOneWidget);
      expect(find.text('Relatório pronto'), findsOneWidget);
      await tester.pump(const Duration(seconds: 15));
      expect(follows, 1);
    });
  });

  group('gerar', () {
    Future<_Env> openGenerate(WidgetTester tester, {double width = 390, bool offline = true}) async {
      final env = await _env(tester);
      await pumpWithLocal(
        tester,
        ReportsPage(repository: env.repo),
        env.local,
        width: width,
        offline: offline,
        agenda: env.agenda,
      );
      await _settle(tester);
      await tester.tap(find.text('Gerar relatório'));
      await _settle(tester);
      return env;
    }

    Future<void> choose(WidgetTester tester, String boxText, String option) async {
      await tester.tap(find.text(boxText));
      await _settle(tester);
      await tester.tap(find.text(option));
      await _settle(tester);
    }

    testWidgets('sem escolher fazenda e talhão: erro escrito, nada na fila', (tester) async {
      final env = await openGenerate(tester);

      await tester.tap(find.text('Gerar PDF'));
      await _settle(tester);

      expect(find.text('Escolha a fazenda.'), findsOneWidget);
      expect(find.text('Escolha o talhão do relatório.'), findsOneWidget);
      expect(await _requests(tester, env.local), isEmpty);
    });

    testWidgets('sem sinal: cascata pelo aparelho, pedido guardado, volta para a lista com "Na fila"', (tester) async {
      final env = await openGenerate(tester);

      expect(find.text('Escolha o talhão antes'), findsOneWidget);
      await choose(tester, 'Selecione', 'Fazenda Boa Vista');
      await choose(tester, 'Selecione', 'Talhão 1');
      expect(find.text('Nenhuma (opcional)'), findsOneWidget);
      await choose(tester, 'Nenhuma (opcional)', 'Soja 2025/26');
      await choose(tester, 'Relatório de Visita Técnica', 'Relatório de Manejo');
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Voltar em 15 dias');

      await tester.tap(find.text('Gerar PDF'));
      await _settle(tester);
      await tester.pump(const Duration(seconds: 1));

      final request = (await _requests(tester, env.local)).single;
      expect(request['method'], 'POST');
      expect(request['path'], '/reports/generate');
      final body = request['body'] as Map<String, dynamic>;
      expect(body, containsPair('farmId', 1));
      expect(body, containsPair('fieldIds', [3]));
      expect(body, containsPair('cycleId', 11));
      expect(body, containsPair('type', 'management'));
      expect(body, containsPair('useAi', true));
      expect(body, containsPair('observation', 'Voltar em 15 dias'));
      expect(body['clientRequestId'], matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));

      expect(find.text('Pedido de relatório guardado'), findsOneWidget);
      expect(find.text('Gerar relatório'), findsOneWidget); // voltou à lista
      expect(find.text('Na fila'), findsOneWidget);
      expect(find.text('Relatório de Manejo'), findsWidgets);
    });

    testWidgets('não há mais tela de espera nem cancelamento', (tester) async {
      await openGenerate(tester);
      await choose(tester, 'Selecione', 'Fazenda Boa Vista');
      await choose(tester, 'Selecione', 'Talhão 2');

      await tester.tap(find.text('Gerar PDF'));
      await _settle(tester);

      expect(find.text('Gerando o relatório'), findsNothing);
      expect(find.text('Cancelar'), findsNothing);
    });

    for (final w in [320.0, 390.0]) {
      testWidgets('formulário com fazenda e talhão de pior caso em $w px, sem estouro', (tester) async {
        await openGenerate(tester, width: w);
        await choose(tester, 'Selecione', 'Fazenda Santa Maria do Rio Preto Grande do Sul Agropecuária e Participações');
        await choose(tester, 'Selecione', 'Talhão da Várzea Baixa junto ao Córrego Água Fria, lado esquerdo da estrada principal');

        expect(tester.takeException(), isNull);
      });
    }
  });

  group('PDF', () {
    final report = Report.fromJson(reportJson(7));

    testWidgets('já baixado abre sem sinal e compartilha o arquivo', (tester) async {
      final env = await _env(tester);
      env.cache(7);
      final shared = _Shared();
      await pumpWithLocal(
        tester,
        ReportPdfPage(report: report, repository: env.repo, viewerBuilder: _pdfStub, share: shared.call),
        env.local,
        offline: true,
      );
      await _io(tester);

      expect(find.text('PDF aberto: 7.pdf'), findsOneWidget);
      await tester.tap(find.byTooltip('Compartilhar PDF'));
      await tester.pump();

      expect(shared.calls, 1);
      expect(shared.file!.path, endsWith('/relatorios/7.pdf'));
      expect(shared.subject, 'Relatório de Visita Técnica');
    });

    testWidgets('sem arquivo e sem sinal: mensagem clara, e "Tentar de novo" abre quando o PDF chega', (tester) async {
      final env = await _env(tester);
      await pumpWithLocal(
        tester,
        ReportPdfPage(report: report, repository: env.repo, viewerBuilder: _pdfStub),
        env.local,
        offline: true,
      );
      await _io(tester);

      expect(find.textContaining('Sem sinal, e este PDF ainda não foi baixado neste aparelho'), findsOneWidget);
      expect(find.byTooltip('Compartilhar PDF'), findsNothing);

      env.cache(7);
      await tester.tap(find.text('Tentar de novo'));
      await _io(tester);

      expect(find.text('PDF aberto: 7.pdf'), findsOneWidget);
    });

    testWidgets('relatório na fila: diz que o PDF é gerado no servidor', (tester) async {
      final env = await _env(tester);
      final pending = (await tester.runAsync(
        () => env.repo.requestGeneration(farmId: 1, fieldId: 3, type: ReportType.visit, clientRequestId: 'k'),
      ))!;
      await pumpWithLocal(
        tester,
        ReportPdfPage(report: pending, repository: env.repo, viewerBuilder: _pdfStub),
        env.local,
        offline: true,
      );
      await _io(tester);

      expect(find.textContaining('ainda está na fila'), findsOneWidget);
    });
  });

  group('enviar', () {
    final report = Report.fromJson(reportJson(7));

    Future<void> pumpSend(
      WidgetTester tester,
      _Env env,
      _Shared shared, {
      Report? target,
      bool offline = false,
      double width = 390,
      String fieldName = 'Talhão 1',
    }) async {
      await pumpWithLocal(
        tester,
        SendReportPage(report: target ?? report, repository: env.repo, fieldName: fieldName, share: shared.call),
        env.local,
        offline: offline,
        width: width,
      );
      await _io(tester);
    }

    testWidgets('mensagem sai com o produtor do aparelho, contato à vista e PDF anexado', (tester) async {
      final env = await _env(tester);
      env.cache(7);
      final shared = _Shared();
      await pumpSend(tester, env, shared);

      expect(find.text('62999990000'), findsOneWidget);
      expect(find.text('joao@exemplo.com'), findsOneWidget);
      expect(
        find.text('Olá, João Pereira! Segue o relatório de visita técnica do talhão Talhão 1. Qualquer dúvida, estou à disposição.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Compartilhar PDF e mensagem'));
      await _io(tester);

      expect(shared.calls, 1);
      expect(shared.file!.path, endsWith('/relatorios/7.pdf'));
      expect(shared.text, startsWith('Olá, João Pereira!'));
      expect(shared.subject, 'Relatório de Visita Técnica - Talhão 1');
    });

    testWidgets('produtor não encontrado: aviso e mensagem genérica, o envio continua possível', (tester) async {
      final env = await _env(tester);
      env.cache(7);
      final shared = _Shared();
      await pumpSend(tester, env, shared, target: Report.fromJson(reportJson(7, farmId: 99)));

      expect(find.textContaining('Não achamos o contato do produtor'), findsOneWidget);
      await tester.tap(find.text('Compartilhar PDF e mensagem'));
      await _io(tester);
      expect(shared.text, startsWith('Olá! Segue'));
    });

    testWidgets('sem sinal conhecido: avisa que enviar exige sinal e não abre o compartilhar', (tester) async {
      final env = await _env(tester);
      env.cache(7);
      final shared = _Shared();
      await pumpSend(tester, env, shared, offline: true);

      await tester.tap(find.text('Compartilhar PDF e mensagem'));
      await tester.pump();

      expect(find.textContaining('Para enviar por WhatsApp ou e-mail é preciso estar conectado'), findsOneWidget);
      expect(shared.calls, 0);
    });

    testWidgets('PDF que nunca foi baixado e sem sinal: mesma mensagem, nada é compartilhado', (tester) async {
      final env = await _env(tester);
      final shared = _Shared();
      await pumpSend(tester, env, shared);

      await tester.tap(find.text('Compartilhar PDF e mensagem'));
      await _io(tester);

      expect(find.textContaining('Para enviar por WhatsApp ou e-mail é preciso estar conectado'), findsOneWidget);
      expect(shared.calls, 0);
    });

    testWidgets('relatório ainda na fila não pode ser enviado', (tester) async {
      final env = await _env(tester);
      final pending = (await tester.runAsync(
        () => env.repo.requestGeneration(farmId: 1, fieldId: 3, type: ReportType.visit, clientRequestId: 'k'),
      ))!;
      final shared = _Shared();
      await pumpSend(tester, env, shared, target: pending);

      await tester.tap(find.text('Compartilhar PDF e mensagem'));
      await tester.pump();

      expect(find.textContaining('ainda está na fila'), findsOneWidget);
      expect(shared.calls, 0);
    });

    for (final w in [320.0, 1024.0]) {
      testWidgets('tela de envio em $w px, sem estouro', (tester) async {
        final env = await _env(tester);
        await pumpSend(
          tester,
          env,
          _Shared(),
          width: w,
          fieldName: 'Talhão da Várzea Baixa junto ao Córrego Água Fria, lado esquerdo da estrada principal',
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('GenerateReportPage sozinha cabe em 320 px', (tester) async {
    final env = await _env(tester);
    await pumpWithLocal(tester, GenerateReportPage(repository: env.repo), env.local, width: 320, agenda: env.agenda);
    expect(tester.takeException(), isNull);
    expect(find.text('Fazenda'), findsOneWidget);
  });
}

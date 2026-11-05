import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/reports/report_models.dart';
import 'package:safralogic_mobile/features/reports/reports_repository.dart';

import 'support/fake_backend.dart';
import 'support/onda7_support.dart';

Map<String, dynamic> reportJson(
  int id, {
  int farmId = 1,
  int fieldId = 3,
  String type = 'visit',
  bool useAi = false,
  int? cycleId,
  String at = '2026-11-05T14:32:00',
}) => {
  'id': id,
  'farmId': farmId,
  'fieldId': fieldId,
  'cycleId': cycleId,
  'type': type,
  'observation': null,
  'useAi': useAi,
  'fileName': 'relatorio-$id.pdf',
  'generatedByName': 'Maria Souza',
  'createdAt': at,
};

Map<String, dynamic> pageJson(List<Map<String, dynamic>> items, {int page = 0, int? total, bool? last}) => {
  'content': items,
  'number': page,
  'totalElements': total ?? items.length,
  'totalPages': 1,
  'last': last ?? true,
};

void main() {
  group('lista de relatórios', () {
    test('usa GET /reports/paged com página e tamanho 20', () async {
      final backend = QueryBackend(
        (r) => FakeReply(200, pageJson([reportJson(1)], total: 1)),
      );
      final repo = ReportsRepository(dio: dioFor(backend));

      final page = await repo.listPage(0);

      expect(backend.last.path, '/reports/paged');
      expect(backend.last.query, {'page': 0, 'size': 20});
      expect(page.items.single.id, 1);
      expect(page.items.single.type, ReportType.visit);
      expect(page.totalElements, 1);
    });

    test('rota paginada ainda fora do ar: cai para GET /reports e pagina no aparelho', () async {
      final all = [
        for (var i = 1; i <= 45; i++)
          reportJson(i, at: '2026-10-${(i % 28 + 1).toString().padLeft(2, '0')}T10:00:00'),
      ];
      final backend = QueryBackend((r) {
        if (r.path == '/reports/paged') return FakeReply(404, {'message': 'Not found'});
        return FakeReply(200, all);
      });
      final repo = ReportsRepository(dio: dioFor(backend));

      final first = await repo.listPage(0);
      final third = await repo.listPage(2);

      expect(first.items, hasLength(20));
      expect(first.totalElements, 45);
      expect(first.isLast, isFalse);
      expect(third.items, hasLength(5));
      expect(third.isLast, isTrue);
      // Do mais recente ao mais antigo, mesmo que o servidor mande fora de ordem.
      final dates = first.items.map((r) => r.createdAt).toList();
      expect(dates, [...dates]..sort((a, b) => b.compareTo(a)));
      // A rota que não existe é tentada uma vez só.
      expect(backend.where('GET', '/reports/paged'), hasLength(1));
      expect(backend.where('GET', '/reports'), hasLength(1));
    });

    test('GET /reports que já devolve uma Page também é aceito', () async {
      final backend = QueryBackend((r) {
        if (r.path == '/reports/paged') return FakeReply(404);
        return FakeReply(200, pageJson([reportJson(9)], total: 60, last: false));
      });
      final repo = ReportsRepository(dio: dioFor(backend));

      final page = await repo.listPage(0);

      expect(page.items.single.id, 9);
      expect(page.totalElements, 60);
      expect(page.isLast, isFalse);
    });

    test('erro que não é 404 sobe para a tela, sem cair para a lista inteira', () async {
      final backend = QueryBackend((r) => FakeReply(500, {'message': 'falhou'}));
      final repo = ReportsRepository(dio: dioFor(backend));

      await expectLater(repo.listPage(0), throwsA(isA<DioException>()));
      expect(backend.requests, hasLength(1));
    });
  });

  group('gerar', () {
    test('manda um talhão só, tipo da API, IA e observação; omite observação vazia', () async {
      final backend = QueryBackend((r) => FakeReply(201, reportJson(7, type: 'full-season', useAi: true)));
      final repo = ReportsRepository(dio: dioFor(backend));

      final report = await repo.generate(
        farmId: 1,
        fieldId: 3,
        cycleId: 11,
        type: ReportType.fullSeason,
        useAi: true,
        observation: '  Voltar em 15 dias  ',
      );
      expect(backend.last.path, '/reports/generate');
      expect(backend.last.body, {
        'farmId': 1,
        'fieldIds': [3],
        'cycleId': 11,
        'type': 'full-season',
        'useAi': true,
        'observation': 'Voltar em 15 dias',
      });
      expect(report.useAi, isTrue);

      await repo.generate(farmId: 1, fieldId: 3, type: ReportType.visit, observation: '   ');
      expect(backend.last.body, {
        'farmId': 1,
        'fieldIds': [3],
        'cycleId': null,
        'type': 'visit',
        'useAi': false,
      });
    });

    test('a espera de rede passa dos 300 s do servidor', () {
      expect(reportGenerationTimeout, greaterThan(const Duration(seconds: 300)));
    });
  });

  group('PDF', () {
    late Directory tmp;

    setUp(() async => tmp = await Directory.systemTemp.createTemp('relatorios_test'));
    tearDown(() async => tmp.delete(recursive: true));

    test('baixa uma vez e reaproveita o arquivo', () async {
      final backend = QueryBackend((r) => FakeReply(200, {'pdf': true}));
      final repo = ReportsRepository(dio: dioFor(backend), tempDir: () async => tmp);
      final report = Report.fromJson(reportJson(5));

      final first = await repo.downloadPdf(report);
      final second = await repo.downloadPdf(report);

      expect(first.path, second.path);
      expect(await first.length(), greaterThan(0));
      expect(backend.where('GET', '/reports/5/pdf'), hasLength(1));
    });

    test('falha de rede não deixa arquivo vazio para trás', () async {
      final repo = ReportsRepository(
        dio: dioFor(FakeBackend.offline()),
        tempDir: () async => tmp,
      );
      final report = Report.fromJson(reportJson(5));

      await expectLater(repo.downloadPdf(report), throwsA(isA<DioException>()));
      expect(File('${tmp.path}/relatorios/5.pdf').existsSync(), isFalse);
    });
  });

  group('contato do produtor', () {
    test('segue fazenda e produtor', () async {
      final backend = QueryBackend((r) {
        if (r.path == '/farms/1') return FakeReply(200, {'id': 1, 'producerId': 8});
        if (r.path == '/producers/8') {
          return FakeReply(200, {'id': 8, 'name': 'João', 'whatsapp': '62999990000', 'email': 'j@x.com'});
        }
        return FakeReply(404);
      });
      final repo = ReportsRepository(dio: dioFor(backend));

      final producer = await repo.producerOfFarm(1);

      expect(producer?.name, 'João');
      expect(producer?.whatsapp, '62999990000');
    });

    test('sem acesso ao produtor devolve nulo, sem quebrar o envio', () async {
      final backend = QueryBackend((r) => FakeReply(404));
      final repo = ReportsRepository(dio: dioFor(backend));

      expect(await repo.producerOfFarm(1), isNull);
    });
  });
}

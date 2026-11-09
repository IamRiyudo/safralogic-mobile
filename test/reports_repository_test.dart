import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';
import 'package:safralogic_mobile/features/reports/report_models.dart';
import 'package:safralogic_mobile/features/reports/reports_repository.dart';

import 'support/biblioteca_support.dart';
import 'support/fake_backend.dart';
import 'support/local_support.dart';
import 'support/onda4_support.dart';
import 'support/onda7_support.dart' show dioFor;

Map<String, dynamic> reportJson(
  int id, {
  int farmId = 1,
  int fieldId = 3,
  String type = 'visit',
  bool useAi = false,
  int? cycleId,
  String at = '2026-11-05T14:32:00',
  String? status,
  String? failureCode,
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
  'status': ?status,
  'failureCode': ?failureCode,
};

Map<String, dynamic> _payload(OutboxEntry e) => jsonDecode(e.payloadJson) as Map<String, dynamic>;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late TestLocal local;
  late Directory tmp;
  late ReportsRepository repo;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('relatorios_test');
    local = TestLocal();
    await seedFarmTree(local);
    repo = ReportsRepository(local: local.data, dio: Dio(), cacheDir: () async => tmp);
  });
  tearDown(() async {
    await local.close();
    await tmp.delete(recursive: true);
  });

  group('lista de relatórios', () {
    test('vem do aparelho, do mais recente ao mais antigo, 20 por página', () async {
      for (var i = 1; i <= 25; i++) {
        await seedIndexed(local, 'reports', reportJson(i, at: '2026-10-${i.toString().padLeft(2, '0')}T10:00:00'));
      }

      final first = await repo.listPage(0);
      expect(first.items, hasLength(20));
      expect(first.totalElements, 25);
      expect(first.items.first.id, 25);
      expect(first.isLast, isFalse);

      final second = await repo.listPage(1);
      expect(second.items.map((r) => r.id), [5, 4, 3, 2, 1]);
      expect(second.isLast, isTrue);
    });
  });

  group('pedir a geração', () {
    test('aparece na hora como pendente e sobe um talhão só, com a chave e os ids do servidor', () async {
      final report = await repo.requestGeneration(
        farmId: 1,
        fieldId: 3,
        cycleId: 11,
        type: ReportType.management,
        useAi: true,
        observation: '  Voltar em 15 dias ',
        clientRequestId: 'chave-1',
        now: DateTime(2026, 11, 5, 9),
      );

      expect(report.id, isNegative);
      expect(report.pending, isTrue);
      expect(report.fileName, 'relatorio-management-20261105.pdf');
      expect((await repo.listPage(0)).items.single.id, report.id);

      final request = _payload((await local.outbox()).single);
      expect(request['method'], 'POST');
      expect(request['path'], '/reports/generate');
      expect(request['body'], {
        'farmId': 1,
        'fieldIds': [3],
        'cycleId': 11,
        'type': 'management',
        'useAi': true,
        'observation': 'Voltar em 15 dias',
        'clientRequestId': 'chave-1',
      });
      // O servidor responde 202 na hora e monta o PDF depois: sem a espera longa de antes.
      expect(request.containsKey('waitSeconds'), isFalse);
    });

    test('sem safra e sem observação, não manda observação e a safra vai nula', () async {
      await repo.requestGeneration(
        farmId: 1,
        fieldId: 3,
        type: ReportType.visit,
        observation: '   ',
        clientRequestId: 'k',
      );

      final body = _payload((await local.outbox()).single)['body'] as Map<String, dynamic>;
      expect(body.containsKey('observation'), isFalse);
      expect(body['cycleId'], isNull);
      expect(body['useAi'], isFalse);
    });

    test('talhão criado sem sinal vai como referência, que o motor troca no envio', () async {
      final field = await local.data.create(
        'fields',
        parentId: 1,
        data: {'farmId': 1, 'identification': 'Talhão novo'},
        request: const SyncRequest(method: 'POST', path: '/fields', body: {}),
      );

      await repo.requestGeneration(
        farmId: 1,
        fieldId: field['id'] as int,
        type: ReportType.visit,
        clientRequestId: 'k',
      );

      final entries = await local.outbox();
      final body = _payload(entries.last)['body'] as Map<String, dynamic>;
      expect((body['fieldIds'] as List).single, startsWith('@local:'));
    });

    test('com sinal, o motor sobe o pedido e o relatório vira o oficial, no mesmo id de tela', () async {
      final backend = FakeBackend((r) => FakeReply(201, reportJson(88, type: 'management')));
      final dio = Dio(BaseOptions(baseUrl: 'http://fake.test'))..httpClientAdapter = backend;
      final online = TestLocal(dio: dio);
      addTearDown(online.close);
      await seedFarmTree(online);
      final onlineRepo = ReportsRepository(local: online.data, dio: dio, cacheDir: () async => tmp);

      final pending = await onlineRepo.requestGeneration(
        farmId: 1,
        fieldId: 3,
        type: ReportType.management,
        clientRequestId: 'k',
      );
      await settleOutbox(online, expectEmpty: true);

      expect(backend.requests.single.path, '/reports/generate');
      expect(await online.outbox(), isEmpty);
      final items = (await onlineRepo.listPage(0)).items;
      expect(items.single.id, 88);
      expect(items.single.pending, isFalse);
      expect((await online.data.byId('reports', pending.id))?['id'], 88);
    });

    test('recusa do servidor fica parada na fila, com o motivo', () async {
      final backend = FakeBackend((r) => FakeReply(422, {'messages': ['Talhão sem dados no período.']}));
      final dio = Dio(BaseOptions(baseUrl: 'http://fake.test'))..httpClientAdapter = backend;
      final online = TestLocal(dio: dio);
      addTearDown(online.close);
      await seedFarmTree(online);

      await ReportsRepository(local: online.data, dio: dio, cacheDir: () async => tmp)
          .requestGeneration(farmId: 1, fieldId: 3, type: ReportType.visit, clientRequestId: 'k');
      await settleOutbox(online, expectEmpty: false);

      final entry = (await online.outbox()).single;
      expect(entry.state, OutboxStates.blocked);
      expect(entry.lastError, 'Talhão sem dados no período.');
    });
  });

  group('situação', () {
    test('lê a situação e o motivo; registro antigo sem o campo é pronto', () {
      final old = Report.fromJson(reportJson(1));
      final generating = Report.fromJson(reportJson(2, status: 'GENERATING'));
      final busy = Report.fromJson(reportJson(3, status: 'FAILED', failureCode: 'SYSTEM_BUSY'));
      final broken = Report.fromJson(reportJson(4, status: 'FAILED', failureCode: 'GENERATION_ERROR'));

      expect(old.ready, isTrue);
      expect(generating.generating, isTrue);
      expect(generating.ready, isFalse);
      expect(busy.failure, ReportFailure.systemBusy);
      expect(busy.canRetry, isTrue);
      expect(broken.canRetry, isFalse);
    });

    test('pedir de novo repete os dados do que falhou, com outra chave', () async {
      final failed = Report.fromJson({
        ...reportJson(7, cycleId: 11, useAi: true, type: 'management', status: 'FAILED', failureCode: 'INTERRUPTED'),
        'observation': 'Voltar em 15 dias',
      });

      final again = await repo.requestAgain(failed, clientRequestId: 'chave-nova');

      expect(again.pending, isTrue);
      expect(_payload((await local.outbox()).single)['body'], {
        'farmId': 1,
        'fieldIds': [3],
        'cycleId': 11,
        'type': 'management',
        'useAi': true,
        'observation': 'Voltar em 15 dias',
        'clientRequestId': 'chave-nova',
      });
    });
  });

  group('PDF', () {
    Future<ReportsRepository> online(SpyBackend backend) async =>
        ReportsRepository(local: local.data, dio: dioOn(backend), cacheDir: () async => tmp);

    test('baixa uma vez, guarda e reaproveita o arquivo', () async {
      final backend = SpyBackend((r) => FakeReply(404), bytesFor: (r) => Uint8List.fromList(utf8.encode('%PDF-1.4')));
      final repository = await online(backend);
      final report = Report.fromJson(reportJson(5));

      final first = await repository.downloadPdf(report);
      final second = await repository.downloadPdf(report);

      expect(first.path, second.path);
      expect(first.path, endsWith('/relatorios/5.pdf'));
      expect(await first.length(), greaterThan(0));
      expect(backend.where('GET', '/reports/5/pdf'), hasLength(1));
    });

    test('já baixado abre sem sinal, sem pedido nenhum', () async {
      final file = File('${tmp.path}/relatorios/5.pdf')..createSync(recursive: true);
      file.writeAsStringSync('%PDF-1.4');
      final repository = ReportsRepository(
        local: local.data,
        dio: dioFor(FakeBackend.offline()),
        cacheDir: () async => tmp,
      );

      final opened = await repository.downloadPdf(Report.fromJson(reportJson(5)));

      expect(opened.path, file.path);
      expect(await repository.cachedPdf(Report.fromJson(reportJson(5))), isNotNull);
    });

    test('sem arquivo e sem sinal: erro claro e nada de arquivo vazio', () async {
      final repository = ReportsRepository(
        local: local.data,
        dio: dioFor(FakeBackend.offline()),
        cacheDir: () async => tmp,
      );
      final report = Report.fromJson(reportJson(5));

      await expectLater(repository.downloadPdf(report), throwsA(isA<ReportNotCachedException>()));
      expect(File('${tmp.path}/relatorios/5.pdf').existsSync(), isFalse);
      expect(await repository.cachedPdf(report), isNull);
    });

    test('erro do servidor sobe como é, sem virar "sem sinal"', () async {
      final repository = await online(SpyBackend((r) => FakeReply(404, {'message': 'Relatório não encontrado'})));

      await expectLater(
        repository.downloadPdf(Report.fromJson(reportJson(5))),
        throwsA(isA<DioException>()),
      );
    });

    test('em geração ou com falha, não pede o PDF ao servidor', () async {
      final backend = SpyBackend((r) => FakeReply(200));
      final repository = await online(backend);

      await expectLater(
        repository.downloadPdf(Report.fromJson(reportJson(5, status: 'GENERATING'))),
        throwsA(isA<ReportNotReadyException>()),
      );
      await expectLater(
        repository.downloadPdf(Report.fromJson(reportJson(6, status: 'FAILED', failureCode: 'SYSTEM_BUSY'))),
        throwsA(isA<ReportFailedException>().having((e) => e.failure, 'failure', ReportFailure.systemBusy)),
      );
      expect(backend.requests, isEmpty);
    });

    test('tela com o relatório ainda em geração abre o PDF se o aparelho já sabe que ficou pronto', () async {
      await seedIndexed(local, 'reports', reportJson(5, status: 'READY'));
      final repository = await online(
        SpyBackend((r) => FakeReply(404), bytesFor: (r) => Uint8List.fromList(utf8.encode('%PDF-1.4'))),
      );

      final file = await repository.downloadPdf(Report.fromJson(reportJson(5, status: 'GENERATING')));

      expect(file.path, endsWith('/relatorios/5.pdf'));
    });

    test('409 do servidor vira o motivo certo, não erro genérico', () async {
      final notReady = await online(SpyBackend((r) => FakeReply(409, {'code': 'REPORT_NOT_READY'})));
      final failed = await online(SpyBackend((r) => FakeReply(409, {'code': 'REPORT_FAILED'})));

      await expectLater(
        notReady.downloadPdf(Report.fromJson(reportJson(5))),
        throwsA(isA<ReportNotReadyException>()),
      );
      await expectLater(
        failed.downloadPdf(Report.fromJson(reportJson(5))),
        throwsA(isA<ReportFailedException>()),
      );
      expect(File('${tmp.path}/relatorios/5.pdf').existsSync(), isFalse);
    });

    test('relatório ainda na fila não tem PDF', () async {
      final pending = await repo.requestGeneration(farmId: 1, fieldId: 3, type: ReportType.visit, clientRequestId: 'k');

      await expectLater(repo.downloadPdf(pending), throwsA(isA<ReportNotReadyException>()));
    });

    test('tela aberta com o id do pedido acha o PDF depois que o servidor confirma', () async {
      final pending = await repo.requestGeneration(farmId: 1, fieldId: 3, type: ReportType.visit, clientRequestId: 'k');
      // O motor confirmou: a linha passa a guardar o dado oficial.
      final row = await (local.db.select(local.db.localRecords)..where((r) => r.tempId.equals(pending.id))).getSingle();
      await (local.db.update(local.db.localRecords)..where((r) => r.localId.equals(row.localId))).write(
        LocalRecordsCompanion(serverId: const Value(88), dataJson: Value(jsonEncode(reportJson(88)))),
      );
      File('${tmp.path}/relatorios/88.pdf')
        ..createSync(recursive: true)
        ..writeAsStringSync('%PDF-1.4');

      final file = await repo.downloadPdf(pending);

      expect(file.path, endsWith('/relatorios/88.pdf'));
    });
  });

  group('dados do aparelho para as telas', () {
    test('safras do talhão, da mais recente à mais antiga', () async {
      final cycles = await repo.cyclesOf(3);
      expect(cycles.map((c) => c.name), ['Soja 2025/26', 'Milho 2025']);
      expect(cycles.first.active, isTrue);
      expect(await repo.cyclesOf(4), isEmpty);
    });

    test('contato do produtor segue fazenda e produtor', () async {
      final producer = await repo.producerOfFarm(1);
      expect(producer?.name, 'João Pereira');
      expect(producer?.whatsapp, '62999990000');
    });

    test('fazenda sem produtor no aparelho devolve nulo, sem quebrar o envio', () async {
      expect(await repo.producerOfFarm(99), isNull);
    });
  });
}

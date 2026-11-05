import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/conflict_resolver.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_engine.dart';

import '../support/fake_backend.dart';

void main() {
  late AppDatabase db;
  late RecordStore store;
  late FakeBackend backend;
  late SyncEngine engine;

  SyncRequest post(String path, Map<String, dynamic> body) =>
      SyncRequest(method: 'POST', path: path, body: body);

  Future<List<OutboxEntry>> outbox() => (db.select(db.outboxEntries)
        ..orderBy([(e) => OrderingTerm.asc(e.seq)]))
      .get();

  Future<LocalRecord> record(String id) =>
      (db.select(db.localRecords)..where((r) => r.localId.equals(id))).getSingle();

  /// Registro que já veio do servidor.
  Future<String> seeded(Map<String, dynamic> data, {int serverId = 7, String etag = '"v1"'}) async {
    final id = newLocalId();
    await db.into(db.localRecords).insert(
      LocalRecordsCompanion.insert(
        localId: id,
        entity: 'operations',
        serverId: Value(serverId),
        dataJson: jsonEncode(data),
        etag: Value(etag),
        updatedAt: DateTime(2026, 11, 1),
      ),
    );
    return id;
  }

  setUp(() {
    db = AppDatabase(
      DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
    );
    store = RecordStore(db, clock: () => DateTime(2026, 11, 5));
    backend = FakeBackend((_) => FakeReply(200, {'id': 1}));
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = backend;
    engine = SyncEngine(db: db, dio: dio, clock: () => DateTime(2026, 11, 5));
  });

  tearDown(() => db.close());

  group('grava no aparelho', () {
    test('dado e pedido entram juntos; falha no pedido desfaz o dado', () async {
      await store.create(
        entity: 'producers',
        data: {'name': 'Ana'},
        request: post('/producers', {'name': 'Ana'}),
      );
      expect(await outbox(), hasLength(1));
      expect(await db.select(db.localRecords).get(), hasLength(1));

      // A transação cai depois de gravar o dado: nada pode sobrar.
      await expectLater(
        db.transaction(() async {
          await db.into(db.localRecords).insert(
            LocalRecordsCompanion.insert(
              localId: 'x',
              entity: 'producers',
              dataJson: '{}',
              updatedAt: DateTime(2026),
            ),
          );
          throw StateError('queda');
        }),
        throwsStateError,
      );
      expect(await db.select(db.localRecords).get(), hasLength(1));
    });

    test('editar o que ainda não subiu entra no pedido pendente', () async {
      final id = await store.create(
        entity: 'producers',
        data: {'name': 'Ana', 'city': 'A'},
        request: post('/producers', {'name': 'Ana', 'city': 'A'}),
      );
      await store.update(
        localId: id,
        data: {'name': 'Ana', 'city': 'B'},
        request: SyncRequest(method: 'PUT', path: '/producers/@local:$id', body: {'city': 'B'}),
      );

      final entries = await outbox();
      expect(entries, hasLength(1));
      expect(jsonDecode(entries.single.payloadJson)['body'], {'name': 'Ana', 'city': 'B'});
    });

    test('excluir o que nunca subiu some sem chamar o servidor', () async {
      final id = await store.create(
        entity: 'producers',
        data: {'name': 'Ana'},
        request: post('/producers', {'name': 'Ana'}),
      );
      await store.delete(
        localId: id,
        request: SyncRequest(method: 'DELETE', path: '/producers/@local:$id'),
      );

      expect(await outbox(), isEmpty);
      expect(await db.select(db.localRecords).get(), isEmpty);
      await engine.upload();
      expect(backend.requests, isEmpty);
    });

    test('duas edições seguidas viram um pedido, com a base da primeira', () async {
      final id = await seeded({'date': '2026-11-03', 'area': 10});
      final put = SyncRequest(method: 'PUT', path: '/operations/7', body: {'area': 11});
      await store.update(localId: id, data: {'date': '2026-11-03', 'area': 11}, request: put);
      await store.update(
        localId: id,
        data: {'date': '2026-11-03', 'area': 12},
        request: SyncRequest(method: 'PUT', path: '/operations/7', body: {'area': 12}),
      );

      final entry = (await outbox()).single;
      expect(jsonDecode(entry.baseJson!)['area'], 10);
      expect(jsonDecode(entry.payloadJson)['body'], {'area': 12});
    });
  });

  group('envia', () {
    test('o filho espera o pai e sai com o id real', () async {
      final farm = await store.create(
        entity: 'farms',
        data: {'name': 'Boa Vista'},
        request: post('/farms', {'name': 'Boa Vista'}),
      );
      await store.create(
        entity: 'fields',
        parentLocalId: farm,
        data: {'identification': 'Talhão 1'},
        request: post('/fields', {'farmId': localRef(farm), 'identification': 'Talhão 1'}),
      );
      backend.handler = (r) => r.path == '/farms'
          ? FakeReply(201, {'id': 40})
          : FakeReply(201, {'id': 90});

      expect(await engine.upload(), UploadOutcome.finished);

      expect(backend.requests.map((r) => r.path), ['/farms', '/fields']);
      expect(backend.last.body['farmId'], 40);
      expect((await record(farm)).serverId, 40);
      expect(await outbox(), isEmpty);
    });

    test('pai recusado segura o filho e deixa passar quem não depende dele', () async {
      final farm = await store.create(
        entity: 'farms',
        data: {'name': 'Recusada'},
        request: post('/farms', {'name': 'Recusada'}),
      );
      await store.create(
        entity: 'fields',
        parentLocalId: farm,
        data: {},
        request: post('/fields', {'farmId': localRef(farm)}),
      );
      final other = await store.create(
        entity: 'farms',
        data: {'name': 'Boa'},
        request: post('/farms', {'name': 'Boa'}),
      );
      backend.handler = (r) => r.body['name'] == 'Recusada'
          ? FakeReply(422, {'messages': ['Estado inválido.']})
          : FakeReply(201, {'id': 41});

      expect(await engine.upload(), UploadOutcome.finished);

      expect(backend.requests.map((r) => r.body['name']), ['Recusada', 'Boa']);
      final entries = await outbox();
      expect(entries, hasLength(2));
      expect(entries.first.state, OutboxStates.blocked);
      expect(entries.first.lastError, 'Estado inválido.');
      expect(entries.last.state, OutboxStates.pending);
      expect((await record(other)).serverId, 41);
    });

    test('sem sinal para a rodada e nada se perde; depois sobe sem duplicar', () async {
      await store.create(
        entity: 'producers',
        data: {'name': 'Ana'},
        request: post('/producers', {'name': 'Ana', 'clientRequestId': 'k1'}),
      );
      await store.create(
        entity: 'producers',
        data: {'name': 'Bia'},
        request: post('/producers', {'name': 'Bia', 'clientRequestId': 'k2'}),
      );
      backend.handler = (_) => throw StateError('offline');

      expect(await engine.upload(), UploadOutcome.offline);
      expect(backend.requests, hasLength(1));
      expect(await outbox(), hasLength(2));

      var next = 1;
      backend.handler = (_) => FakeReply(201, {'id': next++});
      expect(await engine.upload(), UploadOutcome.finished);
      expect(await outbox(), isEmpty);
    });

    test('resposta perdida: a cópia baixada se junta à linha local', () async {
      final mine = await store.create(
        entity: 'farms',
        data: {'name': 'Boa Vista'},
        request: post('/farms', {'name': 'Boa Vista', 'clientRequestId': 'k1'}),
      );
      final copy = await seeded({'name': 'Boa Vista'}, serverId: 40);
      await (db.update(db.localRecords)..where((r) => r.localId.equals(copy)))
          .write(const LocalRecordsCompanion(entity: Value('farms')));
      await db.into(db.localRecords).insert(
        LocalRecordsCompanion.insert(
          localId: 'filho',
          entity: 'fields',
          parentLocalId: Value(copy),
          dataJson: '{}',
          updatedAt: DateTime(2026),
        ),
      );
      backend.handler = (_) => FakeReply(200, {'id': 40, 'name': 'Boa Vista'});

      await engine.upload();

      final farms = await (db.select(db.localRecords)
            ..where((r) => r.entity.equals('farms')))
          .get();
      expect(farms.single.localId, mine);
      expect(farms.single.serverId, 40);
      expect((await record('filho')).parentLocalId, mine);
    });

    test('erro 500 mantém o pedido na ordem e encerra a rodada', () async {
      await store.create(
        entity: 'producers',
        data: {},
        request: post('/producers', {'name': 'Ana'}),
      );
      backend.handler = (_) => FakeReply(500, {'message': 'falhou'});

      expect(await engine.upload(), UploadOutcome.serverUnavailable);

      final entry = (await outbox()).single;
      expect(entry.state, OutboxStates.pending);
      expect(entry.attempts, 1);
    });

    test('pedido demorado leva a própria espera, sobrevive à fila e ao id real', () async {
      final farm = await store.create(
        entity: 'farms',
        data: {'name': 'A'},
        request: post('/farms', {'name': 'A'}),
      );
      await store.create(
        entity: 'reports',
        data: const {},
        request: SyncRequest(
          method: 'POST',
          path: '/reports/generate',
          body: {'farmId': localRef(farm)},
          waitSeconds: 330,
        ),
      );
      backend.handler = (r) => FakeReply(201, {'id': r.path == '/farms' ? 1 : 2});

      await engine.upload();

      expect(backend.last.path, '/reports/generate');
      expect(backend.last.receiveTimeout, const Duration(seconds: 330));
      expect(backend.requests.first.receiveTimeout, isNot(const Duration(seconds: 330)));
    });

    group('resposta que não é o registro', () {
      Future<String> queued(FakeReply reply) async {
        final id = await seeded({'name': 'Laudo'}, serverId: 7);
        await store.enqueueFor(
          localId: id,
          kind: 'diagnose',
          request: const SyncRequest(method: 'POST', path: '/soil-analyses/7/diagnosis'),
        );
        backend.handler = (_) => reply;
        await engine.upload();
        return id;
      }

      test('sem id não apaga o dado guardado', () async {
        final id = await queued(FakeReply(200, {'generated': 3, 'pending': 0}));

        expect(jsonDecode((await record(id)).dataJson)['name'], 'Laudo');
        expect(await outbox(), isEmpty);
      });

      test('com id de outro registro também não', () async {
        final id = await queued(FakeReply(200, {'id': 99, 'name': 'Outro'}));

        final row = await record(id);
        expect(row.serverId, 7);
        expect(jsonDecode(row.dataJson)['name'], 'Laudo');
      });
    });

    test('resposta de um pedido não apaga edição que ainda vai subir', () async {
      final id = await seeded({'title': 'Antes'}, serverId: 7);
      await store.enqueueFor(
        localId: id,
        kind: OutboxKinds.photo,
        request: const SyncRequest(method: 'POST', path: '/visits/7/photos'),
      );
      await store.update(
        localId: id,
        data: {'title': 'Editado'},
        request: const SyncRequest(method: 'PUT', path: '/visits/7', body: {'title': 'Editado'}),
      );
      final seen = <String>[];
      backend.handler = (r) {
        seen.add(r.method);
        if (r.method == 'POST') return FakeReply(200, {'id': 7, 'title': 'Antes', 'fotos': ['a']});
        throw StateError('offline');
      };

      await engine.upload();

      expect(seen, ['POST', 'PUT']);
      expect(jsonDecode((await record(id)).dataJson)['title'], 'Editado');
    });

    test('If-Match sai com a versão em que a pessoa editou', () async {
      final id = await seeded({'area': 10});
      await store.update(
        localId: id,
        data: {'area': 11},
        request: SyncRequest(method: 'PUT', path: '/operations/7', body: {'area': 11}),
      );
      backend.handler = (_) => FakeReply(200, {'id': 7, 'area': 11});

      await engine.upload();

      expect(backend.last.headers['If-Match'], '"v1"');
    });

    test('só o pedido marcado apaga o arquivo depois de subir', () async {
      final dir = await Directory.systemTemp.createTemp('arquivos_');
      addTearDown(() => dir.delete(recursive: true));
      final photo = File('${dir.path}/foto.jpg')..writeAsBytesSync([1]);
      final report = File('${dir.path}/laudo.pdf')..writeAsBytesSync([2]);
      final id = await seeded({'area': 10});
      await store.enqueueFor(
        localId: id,
        kind: OutboxKinds.photo,
        request: SyncRequest(
          method: 'POST',
          path: '/visits/7/photos',
          filePath: photo.path,
          deleteFileAfterSend: true,
        ),
      );
      await store.enqueueFor(
        localId: id,
        kind: 'upload',
        request: SyncRequest(method: 'POST', path: '/laudos', filePath: report.path),
      );
      backend.handler = (_) => FakeReply(200, {'id': 7});

      await engine.upload();

      expect(photo.existsSync(), isFalse);
      expect(report.existsSync(), isTrue);
    });

    test('foto recusada continua no aparelho', () async {
      final dir = await Directory.systemTemp.createTemp('arquivos_');
      addTearDown(() => dir.delete(recursive: true));
      final photo = File('${dir.path}/foto.jpg')..writeAsBytesSync([1]);
      final id = await seeded({'area': 10});
      await store.enqueueFor(
        localId: id,
        kind: OutboxKinds.photo,
        request: SyncRequest(
          method: 'POST',
          path: '/visits/7/photos',
          filePath: photo.path,
          deleteFileAfterSend: true,
        ),
      );
      backend.handler = (_) => FakeReply(413, {'message': 'Grande demais.'});

      await engine.upload();

      expect(photo.existsSync(), isTrue);
    });

    test('excluir confirmado tira o registro do aparelho', () async {
      final id = await seeded({'area': 10});
      await store.delete(
        localId: id,
        request: SyncRequest(method: 'DELETE', path: '/operations/7'),
      );
      backend.handler = (_) => FakeReply(204);

      await engine.upload();

      expect(await db.select(db.localRecords).get(), isEmpty);
    });
  });

  group('outra pessoa mudou o registro', () {
    Future<String> edited(Map<String, dynamic> body) async {
      final id = await seeded({'date': '2026-11-03', 'area': 10, 'operator': 'Ana'});
      await store.update(
        localId: id,
        data: {'date': '2026-11-03', 'area': 10, 'operator': 'Ana', ...body},
        request: SyncRequest(method: 'PUT', path: '/operations/7', body: body),
      );
      return id;
    }

    test('campos diferentes: junta e envia sem incomodar a pessoa', () async {
      await edited({'area': 12});
      var puts = 0;
      backend.handler = (r) {
        if (r.method == 'GET') {
          return FakeReply(200, {'id': 7, 'date': '2026-11-09', 'area': 10, 'operator': 'Ana'});
        }
        puts++;
        return puts == 1 ? FakeReply(412) : FakeReply(200, {'id': 7, 'area': 12});
      };

      expect(await engine.upload(), UploadOutcome.finished);

      expect(puts, 2);
      expect(await outbox(), isEmpty);
    });

    test('mesmo campo: vira conflito com os dois valores e nada se perde', () async {
      final id = await edited({'date': '2026-11-04'});
      backend.handler = (r) => r.method == 'GET'
          ? FakeReply(200, {'id': 7, 'date': '2026-11-06', 'area': 10, 'operator': 'Ana'})
          : FakeReply(412);

      await engine.upload();

      final entry = (await outbox()).single;
      expect(entry.state, OutboxStates.conflict);
      expect(jsonDecode(entry.payloadJson)['body']['date'], '2026-11-04');
      expect(jsonDecode(entry.serverJson!)['date'], '2026-11-06');
      expect(jsonDecode((await record(id)).dataJson)['date'], '2026-11-04');
    });

    test('manter a minha depois do conflito sobe com a escolha da pessoa e esvazia a fila', () async {
      await edited({'date': '2026-11-04', 'area': 12});
      backend.handler = (r) => r.method == 'GET'
          ? FakeReply(200, {'id': 7, 'date': '2026-11-06', 'area': 10, 'operator': 'Ana'})
          : FakeReply(412);
      await engine.upload();
      final conflict = (await outbox()).single;

      await ConflictResolver(() async => db).keepMine(conflict.seq, useServerFor: {'date'});
      backend.handler = (r) => FakeReply(200, {'id': 7, 'date': '2026-11-06', 'area': 12});
      expect(await engine.upload(), UploadOutcome.finished);

      expect(backend.last.method, 'PUT');
      expect(backend.last.body, {'date': '2026-11-06', 'area': 12});
      expect(await outbox(), isEmpty);
    });

    test('pedido em conflito segura os seguintes do mesmo registro', () async {
      final id = await edited({'date': '2026-11-04'});
      await store.enqueueFor(
        localId: id,
        kind: 'finish',
        request: SyncRequest(method: 'PUT', path: '/operations/7/finish'),
      );
      backend.handler = (r) => r.method == 'GET'
          ? FakeReply(200, {'id': 7, 'date': '2026-11-06'})
          : FakeReply(412);

      await engine.upload();

      expect(backend.requests.where((r) => r.path.endsWith('/finish')), isEmpty);
    });

    test('registro que muda sem parar não prende o motor em laço', () async {
      await edited({'area': 12});
      backend.handler = (r) => r.method == 'GET'
          ? FakeReply(200, {'id': 7, 'date': '2026-11-03', 'area': 10, 'operator': 'Ana'})
          : FakeReply(412);

      await engine.upload();

      final puts = backend.requests.where((r) => r.method == 'PUT');
      expect(puts.length, lessThanOrEqualTo(4));
      expect(await outbox(), hasLength(1));
    });

    test('sem sinal na hora de conferir: espera, sem marcar conflito', () async {
      await edited({'area': 12});
      backend.handler = (r) {
        if (r.method == 'GET') throw StateError('offline');
        return FakeReply(412);
      };

      expect(await engine.upload(), UploadOutcome.offline);
      expect((await outbox()).single.state, OutboxStates.pending);
    });
  });
}

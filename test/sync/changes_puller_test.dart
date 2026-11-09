import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/changes_puller.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_coordinator.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_engine.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_entities.dart';

import '../support/fake_backend.dart';

Map<String, dynamic> emptyPage([String? cursor]) => {
  'items': const [],
  'deletedIds': const [],
  'nextCursor': cursor,
  'hasMore': false,
};

void main() {
  late AppDatabase db;
  late FakeBackend backend;
  late ChangesPuller puller;
  late RecordStore store;
  late Dio dio;

  Map<String, FakeReply Function(RecordedRequest)> routes = {};

  Future<List<LocalRecord>> of(String entity) =>
      (db.select(db.localRecords)..where((r) => r.entity.equals(entity))).get();

  setUp(() {
    db = AppDatabase(
      DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
    );
    routes = {};
    backend = FakeBackend((r) {
      final entity = r.path.split('/').last;
      return routes[entity]?.call(r) ?? FakeReply(200, emptyPage());
    });
    dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = backend;
    puller = ChangesPuller(db: db, dio: dio, clock: () => DateTime(2026, 11, 5));
    store = RecordStore(db, clock: () => DateTime(2026, 11, 5));
  });

  tearDown(() => db.close());

  test('baixa de pai para filho e liga o filho ao pai', () async {
    routes['producers'] = (_) => FakeReply(200, {
      ...emptyPage('c1'),
      'items': [
        {'id': 1, 'name': 'José Conceição', 'email': 'jose@x.com'},
      ],
    });
    routes['farms'] = (_) => FakeReply(200, {
      ...emptyPage('c2'),
      'items': [
        {'id': 2, 'name': 'Boa Vista', 'producerId': 1, 'city': 'Rio Verde'},
      ],
    });

    expect(await puller.pullAll(), PullOutcome.finished);

    final producer = (await of('producers')).single;
    final farm = (await of('farms')).single;
    expect(farm.parentLocalId, producer.localId);
    expect(producer.searchText, contains('jose conceicao'));
    final asked = backend.requests.map((r) => r.path.split('/').last).toList();
    expect(asked.indexOf('producers'), lessThan(asked.indexOf('farms')));
  });

  test('segue as páginas e guarda o cursor', () async {
    routes['library'] = (r) => r.query['cursor'] == null
        ? FakeReply(200, {
            ...emptyPage('c1'),
            'hasMore': true,
            'items': [
              {'id': 1, 'name': 'A'},
            ],
          })
        : FakeReply(200, {
            ...emptyPage('c2'),
            'items': [
              {'id': 2, 'name': 'B'},
            ],
          });

    await puller.pullAll();

    expect(await of('library'), hasLength(2));
    await puller.pullAll();
    final last = backend.requests.lastWhere((r) => r.path.endsWith('/library'));
    expect(last.query['cursor'], 'c2');
  });

  test('sem sinal no meio retoma da entidade em que parou', () async {
    routes['library'] = (_) => FakeReply(200, {
      ...emptyPage('c1'),
      'items': [
        {'id': 1, 'name': 'A'},
      ],
    });
    routes['producers'] = (_) => throw StateError('offline');

    expect(await puller.pullAll(), PullOutcome.offline);
    expect(await of('library'), hasLength(1));

    routes.remove('producers');
    backend.requests.clear();
    expect(await puller.pullAll(), PullOutcome.finished);
    expect(backend.requests.first.query['cursor'], 'c1');
  });

  test('dado baixado não passa por cima de edição pendente', () async {
    routes['operations'] = (_) => FakeReply(200, {
      ...emptyPage('c1'),
      'items': [
        {'id': 5, 'fieldId': 1, 'date': '2026-11-03', 'area': 10},
      ],
    });
    await puller.pullAll();
    final row = (await of('operations')).single;
    await store.update(
      localId: row.localId,
      data: {'id': 5, 'area': 99},
      request: const SyncRequest(method: 'PUT', path: '/operations/5', body: {'area': 99}),
    );
    routes['operations'] = (_) => FakeReply(200, {
      ...emptyPage('c2'),
      'items': [
        {'id': 5, 'fieldId': 1, 'date': '2026-11-03', 'area': 20},
      ],
    });

    await puller.pullAll();

    expect(jsonDecode((await of('operations')).single.dataJson)['area'], 99);
  });

  test('grava o ETag: a primeira edição sai com a versão baixada', () async {
    routes['operations'] = (_) => FakeReply(200, {
      ...emptyPage('c1'),
      'items': [
        {'id': 5, 'date': '2026-11-03'},
      ],
      'etags': {'5': '"v9"'},
    });

    await puller.pullAll();
    final row = (await of('operations')).single;
    await store.update(
      localId: row.localId,
      data: {'id': 5},
      request: const SyncRequest(method: 'PUT', path: '/operations/5', body: {'area': 9}),
    );

    expect(row.etag, '"v9"');
    final entry = await db.select(db.outboxEntries).getSingle();
    expect(entry.baseEtag, '"v9"');
  });

  test('reentrega igual não regrava a linha', () async {
    var now = DateTime(2026, 11, 5);
    puller = ChangesPuller(db: db, dio: dio, clock: () => now);
    routes['library'] = (_) => FakeReply(200, {
      ...emptyPage('c1'),
      'items': [
        {'id': 1, 'name': 'A'},
      ],
    });
    await puller.pullAll();

    now = DateTime(2026, 11, 6);
    await puller.pullAll();

    expect((await of('library')).single.updatedAt, DateTime(2026, 11, 5));
  });

  test('o filho baixado antes do pai se liga quando o pai aparece', () async {
    routes['farms'] = (_) => FakeReply(200, {
      ...emptyPage('c1'),
      'items': [
        {'id': 2, 'name': 'Boa Vista', 'producerId': 1},
      ],
    });
    await puller.pullAll();
    expect((await of('farms')).single.parentLocalId, isNull);

    routes['producers'] = (_) => FakeReply(200, {
      ...emptyPage('c2'),
      'items': [
        {'id': 1, 'name': 'Ana'},
      ],
    });
    await puller.pullAll();

    final producer = (await of('producers')).single;
    expect((await of('farms')).single.parentLocalId, producer.localId);
  });

  test('mais linhas que o teto de parâmetros também sai inteiro', () async {
    routes['library'] = (_) => FakeReply(200, {
      ...emptyPage('c1'),
      'items': [
        for (var i = 1; i <= 1200; i++) {'id': i, 'name': 'Item $i'},
      ],
    });
    await puller.pullAll();
    expect(await of('library'), hasLength(1200));

    routes['library'] = (_) => FakeReply(200, {...emptyPage('c2'), 'deletedIds': [for (var i = 1; i <= 1100; i++) i]});
    await puller.pullAll();

    expect(await of('library'), hasLength(100));
  });

  test('excluído no servidor some, menos o que tem envio pendente', () async {
    routes['operations'] = (_) => FakeReply(200, {
      ...emptyPage('c1'),
      'items': [
        {'id': 5, 'date': '2026-11-03'},
        {'id': 6, 'date': '2026-11-04'},
      ],
    });
    await puller.pullAll();
    final rows = await of('operations');
    final kept = rows.firstWhere((r) => r.serverId == 6);
    await store.enqueueFor(
      localId: kept.localId,
      kind: 'finish',
      request: const SyncRequest(method: 'PUT', path: '/operations/6/finish'),
    );
    routes['operations'] = (_) => FakeReply(200, {
      ...emptyPage('c2'),
      'deletedIds': [5, 6, 999],
    });

    await puller.pullAll();

    expect((await of('operations')).map((r) => r.serverId), [6]);
  });

  test('cursor velho recarrega a entidade e tira o que deixou de existir', () async {
    routes['farms'] = (_) => FakeReply(200, {
      ...emptyPage('c1'),
      'items': [
        {'id': 1, 'name': 'A'},
        {'id': 2, 'name': 'B'},
      ],
    });
    await puller.pullAll();
    final local = await store.create(
      entity: 'farms',
      data: {'name': 'Nova'},
      request: const SyncRequest(method: 'POST', path: '/farms', body: {'name': 'Nova'}),
    );
    routes['farms'] = (r) => r.query['cursor'] != null
        ? FakeReply(410, {'message': 'cursor velho'})
        : FakeReply(200, {
            ...emptyPage('c9'),
            'items': [
              {'id': 2, 'name': 'B'},
            ],
          });

    await puller.pullAll();

    final rows = await of('farms');
    expect(rows.map((r) => r.serverId).toSet(), {2, null});
    expect(rows.any((r) => r.localId == local), isTrue);
    expect(await db.select(db.outboxEntries).get(), hasLength(1));
  });

  test('a lista cobre as 11 entidades e a busca ignora acento', () {
    expect(syncEntities.map((e) => e.path).toSet(), hasLength(11));
    expect(searchable('Conceição Ávila'), 'conceicao avila');
  });

  group('coordenador', () {
    late SyncCoordinator coordinator;

    setUp(() {
      coordinator = SyncCoordinator(
        () async => SyncParts(
          db: db,
          engine: SyncEngine(db: db, dio: dio),
          puller: puller,
        ),
      );
      addTearDown(coordinator.dispose);
    });

    test('sobe antes de baixar e zera a fila', () async {
      await store.create(
        entity: 'farms',
        data: {'name': 'Nova'},
        request: const SyncRequest(method: 'POST', path: '/farms', body: {'name': 'Nova'}),
      );
      routes['farms'] = (_) => FakeReply(201, {'id': 7, 'name': 'Nova'});
      final originalHandler = backend.handler;
      backend.handler = (r) => r.method == 'POST'
          ? FakeReply(201, {'id': 7, 'name': 'Nova'})
          : originalHandler(r);
      routes.remove('farms');

      await coordinator.sync();

      expect(backend.requests.first.method, 'POST');
      expect(coordinator.pending, 0);
      expect(coordinator.activity, SyncActivity.idle);
    });

    test('acompanhar uma entidade baixa só ela, sem subir nem tocar nas outras', () async {
      routes['reports'] = (_) => FakeReply(200, {
        ...emptyPage('r1'),
        'items': [
          {'id': 5, 'farmId': 1, 'fieldId': 3, 'type': 'visit', 'status': 'READY', 'createdAt': '2026-11-05T10:00:00'},
        ],
      });

      await coordinator.refresh('reports');

      expect(backend.requests.map((r) => r.path), ['/sync/changes/reports']);
      expect((await of('reports')).single.serverId, 5);
    });

    test('sem sinal diz que está sem sinal e mantém a contagem', () async {
      await store.create(
        entity: 'farms',
        data: {'name': 'Nova'},
        request: const SyncRequest(method: 'POST', path: '/farms', body: {'name': 'Nova'}),
      );
      backend.handler = (_) => throw StateError('offline');

      await coordinator.sync();

      expect(coordinator.activity, SyncActivity.offline);
      expect(coordinator.pending, 1);
    });

    test('pedido recusado conta como atenção, não como pendente', () async {
      await store.create(
        entity: 'farms',
        data: {'name': 'Nova'},
        request: const SyncRequest(method: 'POST', path: '/farms', body: {'name': 'Nova'}),
      );
      backend.handler = (r) => r.method == 'POST'
          ? FakeReply(422, {'messages': ['Recusado.']})
          : FakeReply(200, emptyPage());

      await coordinator.sync();

      expect(coordinator.attention, 1);
      expect(coordinator.pending, 0);
    });

    test('a conta sai no meio: a rodada para e o estado zera', () async {
      await coordinator.sync();
      coordinator.closeAccount();
      expect(coordinator.activity, SyncActivity.idle);
      expect(coordinator.pending, 0);
    });
  });
}

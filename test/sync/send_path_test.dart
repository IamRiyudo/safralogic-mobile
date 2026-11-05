import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_engine.dart';
import 'package:safralogic_mobile/core/sync/pending_sends.dart';

class Reply {
  Reply(this.status, [this.json, this.etag, this.raw]);
  final int status;
  final Object? json;
  final String? etag;
  final String? raw;
}

class Lost implements Exception {}

class Gate implements HttpClientAdapter {
  Gate(this.h);
  Future<Reply> Function(RequestOptions o) h;
  final seen = <String>[];
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    seen.add('${o.method} ${o.path} ${o.headers['If-Match'] ?? ''}');
    try {
      final r = await h(o);
      return ResponseBody.fromString(r.raw ?? (r.json == null ? '' : jsonEncode(r.json)), r.status, headers: {
        Headers.contentTypeHeader: [r.raw != null ? 'text/html' : Headers.jsonContentType],
        if (r.etag != null) 'etag': [r.etag!],
      });
    } on Lost {
      throw DioException(requestOptions: o, type: DioExceptionType.receiveTimeout, error: 'perdeu a resposta');
    }
  }
  @override
  void close({bool force = false}) {}
}

void main() {
  late AppDatabase db;
  late RecordStore store;
  late Gate gate;
  late SyncEngine engine;
  late PendingSends pending;

  Future<List<OutboxEntry>> outbox() => db.select(db.outboxEntries).get();
  Future<LocalRecord> rec(String id) =>
      (db.select(db.localRecords)..where((r) => r.localId.equals(id))).getSingle();
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 30));
  SyncRequest post(String p, Map<String, dynamic> b) => SyncRequest(method: 'POST', path: p, body: b);

  Future<String> seeded(String entity, int sid, Map<String, dynamic> data, {String? etag, String? parent}) async {
    final id = newLocalId();
    await db.into(db.localRecords).insert(LocalRecordsCompanion.insert(
      localId: id, entity: entity, serverId: Value(sid), parentLocalId: Value(parent),
      dataJson: jsonEncode(data), etag: Value(etag), updatedAt: DateTime(2026),
    ));
    return id;
  }

  setUp(() async {
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    store = RecordStore(db);
    gate = Gate((_) async => Reply(200, {'id': 1}));
    final dio = Dio(BaseOptions(baseUrl: 'http://t'))..httpClientAdapter = gate;
    engine = SyncEngine(db: db, dio: dio);
    pending = PendingSends(database: () async => db);
    await pending.start();
    addTearDown(() async { pending.dispose(); await db.close(); });
  });


  test('C1 edicao feita durante a rodada sobe na mesma rodada', () async {
    await store.create(entity: 'producers', data: {'name': 'A'}, request: post('/producers', {'name': 'A', 'clientRequestId': 'ka'}));
    final b = await store.create(entity: 'producers', data: {'name': 'B'}, request: post('/producers', {'name': 'B', 'clientRequestId': 'kb'}));
    final bodies = <dynamic>[];
    gate.h = (o) async {
      bodies.add(o.data);
      if ((o.data as Map)['name'] == 'A') {
        await store.update(localId: b, data: {'name': 'B corrigido'}, request: SyncRequest(method: 'PUT', path: '/producers/@local:$b', body: {'name': 'B corrigido'}));
        return Reply(201, {'id': 10, 'name': 'A'});
      }
      return Reply(201, {'id': 11, 'name': (o.data as Map)['name']});
    };
    await engine.upload();
    expect(bodies.any((x) => (x as Map)['name'] == 'B corrigido'), isTrue);
  });

  test('C1b edicao durante o envio do proprio pedido nao some nem e sobrescrita', () async {
    final id = await seeded('operations', 7, {'id': 7, 'area': 1}, etag: 'v1');
    await store.update(localId: id, data: {'id': 7, 'area': 2}, request: SyncRequest(method: 'PUT', path: '/operations/7', body: {'area': 2}));
    var calls = 0;
    gate.h = (o) async {
      if (++calls == 1) {
        await store.update(localId: id, data: {'id': 7, 'area': 3}, request: SyncRequest(method: 'PUT', path: '/operations/7', body: {'area': 3}));
        return Reply(200, {'id': 7, 'area': 2}, 'v2');
      }
      return Reply(200, {'id': 7, 'area': 3}, 'v3');
    };
    await engine.upload();
    expect(calls, 1);
    final e = (await outbox()).single;
    expect(jsonDecode(e.payloadJson)['body'], {'area': 3});
    expect(jsonDecode((await rec(id)).dataJson)['area'], 3);
    await engine.upload();
    expect(await outbox(), isEmpty);
  });

  test('C1c criacao editada durante o envio vira PUT para o registro criado', () async {
    final id = await store.create(entity: 'farms', data: {'name': 'Velho'}, request: post('/farms', {'name': 'Velho', 'clientRequestId': 'k1'}));
    var calls = 0;
    gate.h = (o) async {
      if (++calls == 1) {
        await store.update(localId: id, data: {'name': 'Novo'}, request: SyncRequest(method: 'PUT', path: '/farms/@local:$id', body: {'name': 'Novo'}));
        return Reply(201, {'id': 50, 'name': 'Velho'}, 'e1');
      }
      return Reply(200, {'id': 50, 'name': 'Novo'}, 'e2');
    };
    await engine.upload();
    expect((await rec(id)).serverId, 50);
    expect(await outbox(), hasLength(1));
    await engine.upload();
    expect(gate.seen.last, startsWith('PUT /farms/50'));
    expect(await outbox(), isEmpty);
  });

  test('C1d visita editada durante o envio vai para /visits, nao para o caminho da criacao', () async {
    final id = await store.create(entity: 'visits', data: {'title': 'Velha'}, request: post('/fields/3/visits', {'title': 'Velha', 'clientRequestId': 'k1'}));
    var calls = 0;
    gate.h = (o) async {
      if (++calls == 1) {
        await store.update(localId: id, data: {'title': 'Nova'}, request: SyncRequest(method: 'PUT', path: '/visits/@local:$id', body: {'title': 'Nova'}));
        return Reply(201, {'id': 60, 'title': 'Velha'}, 'e1');
      }
      return Reply(200, {'id': 60, 'title': 'Nova'}, 'e2');
    };
    await engine.upload();
    await engine.upload();
    expect(gate.seen.last, startsWith('PUT /visits/60'));
  });

  test('C2 resposta perdida + edicao: a correcao sai como PUT separado e nao some', () async {
    final id = await store.create(entity: 'farms', data: {'name': 'Velho'}, request: post('/farms', {'name': 'Velho', 'clientRequestId': 'k1'}));
    final server = <String, Map<String, dynamic>>{};
    var first = true;
    gate.h = (o) async {
      if (o.method == 'PUT') return Reply(200, {'id': 50, 'name': (o.data as Map)['name']}, 'e2');
      final key = (o.data as Map)['clientRequestId'] as String;
      final replay = server[key];
      server[key] ??= {'id': 50, 'name': (o.data as Map)['name']};
      if (first) { first = false; throw Lost(); }
      return Reply(replay == null ? 201 : 200, server[key], 'e1');
    };
    expect(await engine.upload(), UploadOutcome.offline);
    await store.update(localId: id, data: {'name': 'Novo'}, request: SyncRequest(method: 'PUT', path: '/farms/@local:$id', body: {'name': 'Novo'}));
    expect(await outbox(), hasLength(2));
    await engine.upload();
    await engine.upload();
    expect(await outbox(), isEmpty);
    expect(gate.seen.where((s) => s.startsWith('PUT')), hasLength(1));
    expect(jsonDecode((await rec(id)).dataJson)['name'], 'Novo');
  });

  test('C2b criacao recusada de vez ainda absorve a edicao e volta a tentar', () async {
    final id = await store.create(entity: 'farms', data: {'name': 'F', 'city': ''}, request: post('/farms', {'name': 'F', 'city': '', 'clientRequestId': 'k1'}));
    gate.h = (o) async => Reply(400, {'message': 'cidade obrigatoria'});
    await engine.upload();
    expect((await outbox()).single.state, OutboxStates.blocked);
    await store.update(localId: id, data: {'name': 'F', 'city': 'Y'}, request: SyncRequest(method: 'PUT', path: '/farms/@local:$id', body: {'city': 'Y'}));
    final e = (await outbox()).single;
    expect(e.state, OutboxStates.pending);
    expect(jsonDecode(e.payloadJson)['body']['city'], 'Y');
    expect(jsonDecode(e.payloadJson)['body']['clientRequestId'], 'k1');
  });

  test('M1 chave so troca em 409; retry mantem a chave', () async {
    await store.create(entity: 'farms', data: {'name': 'F'}, request: post('/farms', {'name': 'F', 'clientRequestId': 'k1'}));
    gate.h = (o) async => Reply(400, {'message': 'invalido'});
    await engine.upload();
    await pending.retry((await Future.delayed(const Duration(milliseconds: 30), () => pending.all.single)));
    expect(jsonDecode((await outbox()).single.payloadJson)['body']['clientRequestId'], 'k1');
    gate.h = (o) async => Reply(409, {'message': 'chave usada'});
    await engine.upload();
    final e = (await outbox()).single;
    expect(e.state, OutboxStates.blocked);
    expect(jsonDecode(e.payloadJson)['body']['clientRequestId'], isNot('k1'));
  });

  test('A5 DELETE reenviado que recebe 404 ou 410 conta como feito', () async {
    for (final status in [404, 410]) {
      final id = await seeded('operations', 7 + status, {'id': 7}, etag: 'v1');
      await store.delete(localId: id, request: SyncRequest(method: 'DELETE', path: '/operations/${7 + status}'));
      gate.h = (o) async => Reply(status, {'message': 'nao encontrada'});
      await engine.upload();
      expect(await outbox(), isEmpty, reason: '$status');
      expect(await (db.select(db.localRecords)..where((r) => r.localId.equals(id))).get(), isEmpty);
    }
  });

  test('A1 arquivo sumido para so aquele pedido e a rodada segue', () async {
    final v = await seeded('visits', 7, {'id': 7});
    await store.enqueueFor(localId: v, kind: OutboxKinds.photo, request: const SyncRequest(method: 'POST', path: '/visits/7/photos', body: {'clientPhotoId': 'p'}, filePath: '/nao/existe/foto.jpg', deleteFileAfterSend: true));
    await store.create(entity: 'farms', data: {'name': 'F'}, request: post('/farms', {'name': 'F', 'clientRequestId': 'k'}));
    expect(await engine.upload(), UploadOutcome.finished);
    final first = (await outbox()).first;
    expect(first.state, OutboxStates.blocked);
    expect(first.lastError, contains('foto'));
    expect(gate.seen, hasLength(1));
  });

  test('A2 5xx fixo para o pedido depois de 5 tentativas e a rodada segue', () async {
    await store.create(entity: 'producers', data: {'name': 'P'}, request: post('/producers', {'name': 'P', 'clientRequestId': 'k'}));
    await store.create(entity: 'library', data: {'name': 'L'}, request: post('/library', {'name': 'L', 'clientRequestId': 'k2'}));
    gate.h = (o) async => (o.data as Map)['name'] == 'P' ? Reply(500, {'message': 'x'}) : Reply(201, {'id': 3});
    for (var i = 0; i < 4; i++) {
      expect(await engine.upload(), UploadOutcome.serverUnavailable);
    }
    expect((await outbox()).first.state, OutboxStates.pending);
    expect(await engine.upload(), UploadOutcome.finished);
    final left = await outbox();
    expect(left.single.state, OutboxStates.blocked);
    expect(left.single.lastError, isNotNull);
  });

  test('M3 referencia a registro apagado para o pedido com erro', () async {
    final lib = await store.create(entity: 'library', data: {'name': 'L'}, request: post('/library', {'name': 'L', 'clientRequestId': 'k'}));
    await store.create(entity: 'reports', data: {'fileName': 'r'}, request: post('/reports/generate', {'farmId': '@local:$lib', 'clientRequestId': 'k2'}));
    await store.delete(localId: lib, request: const SyncRequest(method: 'DELETE', path: '/library/x'));
    expect(await engine.upload(), UploadOutcome.finished);
    final e = (await outbox()).single;
    expect(e.state, OutboxStates.blocked);
    expect(e.lastError, isNotNull);
  });

  test('M4 criacao com 2xx sem id fica parada', () async {
    final id = await store.create(entity: 'farms', data: {'name': 'F'}, request: post('/farms', {'name': 'F', 'clientRequestId': 'k'}));
    gate.h = (o) async => Reply(200, null, null, '<html>portal</html>');
    expect(await engine.upload(), UploadOutcome.finished);
    expect((await outbox()).single.state, OutboxStates.blocked);
    expect((await rec(id)).serverId, isNull);
  });
}

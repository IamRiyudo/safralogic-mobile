import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_engine.dart';
import '../support/fake_backend.dart';

class _NoConnection implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<List<int>>? body, Future<void>? cancel) =>
      throw DioException.connectionError(requestOptions: options, reason: 'sem rota');
  @override
  void close({bool force = false}) {}
}

/// 412 no PUT; a pessoa edita enquanto o GET da reconciliação está no ar.
class _EditsDuringRead implements HttpClientAdapter {
  _EditsDuringRead(this.edit);
  final Future<void> Function() edit;
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<List<int>>? body, Future<void>? cancel) async {
    if (options.method == 'GET') {
      await edit();
      return ResponseBody.fromString(jsonEncode({'id': 8, 'a': 0, 'b': 9}), 200, headers: {
        'content-type': ['application/json'],
        'etag': ['"v2"'],
      });
    }
    return ResponseBody.fromString('{}', 412, headers: {
      'content-type': ['application/json'],
    });
  }
  @override
  void close({bool force = false}) {}
}

void main() {
  late AppDatabase db; late RecordStore store; late SyncEngine engine; var calls = 0; var reply = 200;
  setUp(() {
    calls = 0; reply = 200;
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    store = RecordStore(db);
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = FakeBackend((_) { calls++; return FakeReply(reply, {'id': 7}); });
    engine = SyncEngine(db: db, dio: dio);
  });
  tearDown(() => db.close());
  test('editar e excluir offline: DELETE sai', () async {
    final id = newLocalId();
    await db.into(db.localRecords).insert(LocalRecordsCompanion.insert(localId: id, entity: 'operations', serverId: const Value(7), dataJson: jsonEncode({'id': 7}), etag: const Value('"v1"'), updatedAt: DateTime(2026)));
    await store.update(localId: id, data: {'id': 7, 'a': 1}, request: const SyncRequest(method: 'PUT', path: '/operations/7', body: {'a': 1}));
    await store.delete(localId: id, request: const SyncRequest(method: 'DELETE', path: '/operations/7'));
    await engine.upload();
    expect(calls, greaterThan(0), reason: 'nenhum pedido saiu');
  });
  test('sem conexão nada saiu: a criação segue aceitando edição', () async {
    final id = await store.create(entity: 'operations', data: {'a': 0}, request: const SyncRequest(method: 'POST', path: '/operations', body: {'a': 0, 'clientRequestId': 'k'}));
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = _NoConnection();
    await SyncEngine(db: db, dio: dio).upload();
    await store.update(localId: id, data: {'a': 1}, request: const SyncRequest(method: 'PUT', path: '/operations/x', body: {'a': 1}));
    expect(await db.select(db.outboxEntries).get(), hasLength(1));
  });
  test('edição durante a releitura do 412 não é sobrescrita', () async {
    final id = newLocalId();
    await db.into(db.localRecords).insert(LocalRecordsCompanion.insert(localId: id, entity: 'operations', serverId: const Value(8), dataJson: jsonEncode({'id': 8, 'a': 0}), etag: const Value('"v1"'), updatedAt: DateTime(2026)));
    await store.update(localId: id, data: {'id': 8, 'a': 1}, request: const SyncRequest(method: 'PUT', path: '/operations/8', body: {'a': 1}));
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = _EditsDuringRead(() => store.update(localId: id, data: {'id': 8, 'a': 2}, request: const SyncRequest(method: 'PUT', path: '/operations/8', body: {'a': 2})));
    await SyncEngine(db: db, dio: dio).upload();
    final entry = (await db.select(db.outboxEntries).get()).single;
    expect((jsonDecode(entry.payloadJson) as Map)['body'], containsPair('a', 2));
  });
  test('criação ambígua recusada: edição chega ao POST', () async {
    final id = await store.create(entity: 'operations', data: {'a': 0}, request: const SyncRequest(method: 'POST', path: '/operations', body: {'a': 0, 'clientRequestId': 'k'}));
    await db.update(db.outboxEntries).write(const OutboxEntriesCompanion(maybeCreated: Value(true)));
    reply = 422;
    await engine.upload();
    await store.update(localId: id, data: {'a': 1}, request: const SyncRequest(method: 'PUT', path: '/operations/x', body: {'a': 1}));
    final rows = await db.select(db.outboxEntries).get();
    expect(rows, hasLength(1), reason: 'edição foi para pedido separado atrás do POST parado');
  });
}

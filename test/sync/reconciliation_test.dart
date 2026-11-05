import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/changes_puller.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_engine.dart';
import 'package:safralogic_mobile/core/sync/pending_sends.dart';

class Reply {
  Reply(this.status, [this.json, this.etag]);
  final int status;
  final Object? json;
  final String? etag;
}

/// Servidor falso: guarda o pedido recebido e responde pelo manipulador.
class Gate implements HttpClientAdapter {
  Gate(this.handler);
  Reply Function(RequestOptions o) handler;
  final seen = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    seen.add('${o.method} ${o.path} ${o.headers['If-Match'] ?? ''}');
    final r = handler(o);
    return ResponseBody.fromString(
      r.json == null ? '' : jsonEncode(r.json),
      r.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        if (r.etag != null) 'etag': [r.etag!],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Reply emptyPage(RequestOptions o) => Reply(200, {
  'items': [],
  'etags': {},
  'deletedIds': [],
  'nextCursor': 'c2',
  'hasMore': false,
});

void main() {
  late AppDatabase db;
  late RecordStore store;
  late Gate gate;
  late SyncEngine engine;
  late ChangesPuller puller;
  late PendingSends pending;

  Future<List<OutboxEntry>> outbox() => db.select(db.outboxEntries).get();
  Future<LocalRecord?> rec(String id) => (db.select(
    db.localRecords,
  )..where((r) => r.localId.equals(id))).getSingleOrNull();
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 30));

  Future<String> seeded(
    String entity,
    int sid,
    Map<String, dynamic> data, {
    String? etag,
    String? parent,
  }) async {
    final id = newLocalId();
    await db.into(db.localRecords).insert(
      LocalRecordsCompanion.insert(
        localId: id,
        entity: entity,
        serverId: Value(sid),
        parentLocalId: Value(parent),
        dataJson: jsonEncode(data),
        etag: Value(etag),
        updatedAt: DateTime(2026),
      ),
    );
    return id;
  }

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
    );
    store = RecordStore(db);
    gate = Gate((_) => Reply(200, {'id': 1}));
    final dio = Dio(BaseOptions(baseUrl: 'http://t'))..httpClientAdapter = gate;
    engine = SyncEngine(db: db, dio: dio);
    puller = ChangesPuller(db: db, dio: dio);
    pending = PendingSends(database: () async => db);
    await pending.start();
    addTearDown(() async {
      pending.dispose();
      await db.close();
    });
  });

  group('ação depois de edição', () {
    Future<String> editedThenFinalized() async {
      final id = await seeded('visits', 7, {'id': 7, 'title': 'a'}, etag: 'v1');
      await store.update(
        localId: id,
        data: {'id': 7, 'title': 'b'},
        request: const SyncRequest(method: 'PUT', path: '/visits/7', body: {'title': 'b'}),
      );
      await store.update(
        localId: id,
        kind: 'finalize',
        data: {'id': 7, 'title': 'b', 'status': 'FINALIZED'},
        request: const SyncRequest(
          method: 'PUT',
          path: '/visits/7/finalize',
          body: {'finishedAt': 'x'},
        ),
      );
      return id;
    }

    test('o ETag novo da edição segue para a ação do mesmo registro', () async {
      await editedThenFinalized();
      var etag = 'v1';
      gate.handler = (o) {
        if (o.headers['If-Match'] != etag) return Reply(412);
        etag = 'v2';
        return Reply(200, {'id': 7}, etag);
      };
      await engine.upload();
      expect(await outbox(), isEmpty);
      expect(gate.seen.last, 'PUT /visits/7/finalize v2');
    });

    test('412 numa ação lê o registro, não o caminho da ação, e reenvia', () async {
      await editedThenFinalized();
      var etag = 'v1';
      gate.handler = (o) {
        if (o.method == 'GET') {
          return o.path == '/visits/7'
              ? Reply(200, {'id': 7, 'title': 'b'}, etag)
              : Reply(405);
        }
        if (o.headers['If-Match'] != etag) return Reply(412);
        etag = 'v2';
        // A resposta da edição chega sem ETag, como a de um upload de foto.
        return Reply(200, {'id': 7});
      };
      await engine.upload();
      expect(await outbox(), isEmpty);
      expect(gate.seen, contains('GET /visits/7 '));
      expect(gate.seen.last, 'PUT /visits/7/finalize v2');
    });
  });
}

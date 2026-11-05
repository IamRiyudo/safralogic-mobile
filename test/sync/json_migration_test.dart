import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/storage/json_store.dart';
import 'package:safralogic_mobile/core/sync/engine/json_migration.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_engine.dart';
import 'package:safralogic_mobile/core/sync/sync_job.dart';
import 'package:safralogic_mobile/features/visit/pending_visit.dart';

import '../support/fake_backend.dart';

void main() {
  late AppDatabase db;
  late JsonStore store;
  late Directory dir;

  Future<List<OutboxEntry>> outbox() => (db.select(db.outboxEntries)
        ..orderBy([(e) => OrderingTerm.asc(e.seq)]))
      .get();

  PendingVisit visit({int? serverId, int uploaded = 0, List<String> photos = const []}) =>
      PendingVisit(
        localId: 'v1',
        fieldId: 3,
        title: 'Vistoria',
        date: DateTime(2026, 11, 5),
        createdAt: DateTime(2026, 11, 5),
        clientRequestId: 'chave-1',
        serverId: serverId,
        uploadedPhotos: uploaded,
        photos: photos,
      );

  SyncJob job({bool blocked = false}) => SyncJob(
    localId: 'j1',
    kind: SyncKinds.createOperation,
    method: 'POST',
    path: '/operations',
    title: 'Plantio',
    createdAt: DateTime(2026, 11, 5),
    body: {'fieldId': 3, 'type': 'PLANTING'},
    clientRequestId: 'chave-2',
    blocked: blocked,
    lastError: blocked ? 'Recusado.' : null,
  );

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
    );
    dir = await Directory.systemTemp.createTemp('migracao_');
    addTearDown(() => dir.delete(recursive: true));
    store = JsonStore(() async => dir);
  });

  tearDown(() => db.close());

  Future<void> runMigration() => JsonQueueMigration(db, store).run();

  test('sem arquivo antigo não faz nada', () async {
    await runMigration();
    expect(await outbox(), isEmpty);
  });

  test('visita inteira vira criação e uma foto por pedido, na ordem', () async {
    await store.write('fila_visitas', [
      visit(photos: ['/a.jpg', '/b.jpg']).toJson(),
    ]);

    await runMigration();

    final entries = await outbox();
    expect(entries.map((e) => e.kind), ['create', 'photo', 'photo']);
    final create = jsonDecode(entries.first.payloadJson);
    expect(create['path'], '/fields/3/visits');
    expect(create['body']['clientRequestId'], 'chave-1');
    expect(jsonDecode(entries[1].payloadJson)['filePath'], '/a.jpg');
  });

  test('visita já criada leva só as fotos que faltam, com o id do servidor', () async {
    await store.write('fila_visitas', [
      visit(serverId: 44, uploaded: 1, photos: ['/a.jpg', '/b.jpg']).toJson(),
    ]);

    await runMigration();

    final entries = await outbox();
    expect(entries.map((e) => e.kind), ['photo']);
    expect(jsonDecode(entries.single.payloadJson)['filePath'], '/b.jpg');
    final record = await db.select(db.localRecords).getSingle();
    expect(record.serverId, 44);
  });

  test('o registro migrado abre nas telas, com id temporário', () async {
    await store.write('fila_visitas', [visit().toJson()]);
    await store.write('fila_envios', [job().toJson()]);

    await runMigration();

    final rows = await db.select(db.localRecords).get();
    expect(rows, hasLength(2));
    for (final row in rows) {
      final id = jsonDecode(row.dataJson)['id'] as int;
      expect(id, isNegative);
      expect(row.tempId, id);
    }
  });

  test('registro já criado usa o id do servidor', () async {
    await store.write('fila_visitas', [visit(serverId: 44, photos: ['/a.jpg']).toJson()]);

    await runMigration();

    final row = await db.select(db.localRecords).getSingle();
    expect(jsonDecode(row.dataJson)['id'], 44);
    expect(row.tempId, isNull);
  });

  test('recusa e motivo continuam parados para a pessoa decidir', () async {
    await store.write('fila_envios', [job(blocked: true).toJson()]);

    await runMigration();

    final entry = (await outbox()).single;
    expect(entry.state, OutboxStates.blocked);
    expect(entry.lastError, 'Recusado.');
    expect(jsonDecode(entry.payloadJson)['body']['clientRequestId'], 'chave-2');
  });

  test('repetir depois de queda não duplica', () async {
    final content = [visit(photos: ['/a.jpg']).toJson()];
    await store.write('fila_visitas', content);
    await runMigration();
    await store.write('fila_visitas', content);

    await runMigration();

    expect(await outbox(), hasLength(2));
    expect(await db.select(db.localRecords).get(), hasLength(1));
  });

  test('o arquivo sai do caminho só depois de importar, com cópia guardada', () async {
    await store.write('fila_envios', [job().toJson()]);

    await runMigration();

    expect(await store.read('fila_envios'), isNull);
    expect(await store.read('fila_envios.migrado'), isNotNull);
  });

  test('a visita migrada sobe de verdade e apaga a foto enviada', () async {
    final photo = File('${dir.path}/foto.jpg')..writeAsBytesSync([1, 2, 3]);
    await store.write('fila_visitas', [
      visit(photos: [photo.path]).toJson(),
    ]);
    await runMigration();
    final backend = FakeBackend(
      (r) => FakeReply(r.path.endsWith('/visits') ? 201 : 200, {'id': 55, 'fotos': ['x']}),
    );
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = backend;

    final outcome = await SyncEngine(db: db, dio: dio).upload();

    expect(outcome, UploadOutcome.finished);
    expect(backend.requests.map((r) => r.path), ['/fields/3/visits', '/visits/55/photos']);
    expect(await outbox(), isEmpty);
    expect(photo.existsSync(), isFalse);
  });
}

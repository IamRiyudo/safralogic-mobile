import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/storage/json_store.dart';
import 'package:safralogic_mobile/core/sync/engine/local_data.dart';
import 'package:safralogic_mobile/core/sync/engine/json_migration.dart';
import 'package:safralogic_mobile/core/sync/pending_sends.dart';
import 'package:safralogic_mobile/core/sync/sync_job.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/visit/pending_visit.dart';

/// A fila antiga, no formato que o app gravava (`toJson` de `PendingVisit` e `SyncJob`),
/// vira fila do banco e aparece nas telas como qualquer registro.
void main() {
  late AppDatabase db;
  late JsonStore store;
  late Directory dir;
  late LocalData local;

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    dir = await Directory.systemTemp.createTemp('antiga_');
    store = JsonStore(() async => dir);
    local = LocalData(database: () async => db, onWrite: () {});
    addTearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });
  });

  PendingVisit visit({int? serverId, String key = 'chave-v'}) => PendingVisit(
    localId: 'visita-1',
    fieldId: 3,
    title: 'Vistoria de pragas',
    date: DateTime(2026, 11, 2),
    createdAt: DateTime(2026, 11, 2, 9),
    clientRequestId: key,
    diagnostico: 'Lagarta',
    diagnosticItems: const [DiagnosticItem(name: 'Ferrugem', nivel: 'SEVERO')],
    photos: const ['/conta/visitas/1.jpg'],
    serverId: serverId,
  );

  SyncJob operation() => SyncJob(
    localId: 'op-1',
    kind: SyncKinds.createOperation,
    method: 'POST',
    path: '/operations',
    title: 'Plantio',
    createdAt: DateTime(2026, 11, 2),
    body: {
      'fieldId': 3,
      'type': 'PLANTING',
      'date': '2026-11-20',
      'time': '07:30:00',
      'area': 10,
    },
    clientRequestId: 'chave-o',
  );

  test(
    'a visita da fila antiga é lida pela agenda, com id negativo, sem estourar',
    () async {
      await store.write('fila_visitas', [visit().toJson()]);

      await JsonQueueMigration(db, store).run();

      final saved = Visit.fromJson((await local.all('visits')).single);
      expect(saved.id, isNegative);
      expect(saved.title, 'Vistoria de pragas');
      expect(saved.open, isTrue);
      expect(saved.diagnosticItems.single.name, 'Ferrugem');
      expect(await local.byId('visits', saved.id), isNotNull);
    },
  );

  test('visita já criada no servidor leva o id dele', () async {
    await store.write('fila_visitas', [visit(serverId: 44).toJson()]);

    await JsonQueueMigration(db, store).run();

    expect(Visit.fromJson((await local.all('visits')).single).id, 44);
  });

  test('a operação da fila antiga também vira registro legível', () async {
    await store.write('fila_envios', [operation().toJson()]);

    await JsonQueueMigration(db, store).run();

    final saved = Operation.fromJson((await local.all('operations')).single);
    expect(saved.id, isNegative);
    expect(saved.type, OperationType.planting);
  });

  test('a lista "Aguardando envio" mostra a visita antiga com a foto, uma linha só', () async {
    await store.write('fila_visitas', [visit().toJson()]);
    await JsonQueueMigration(db, store).run();
    final pending = PendingSends(database: () async => db);
    addTearDown(pending.dispose);

    await pending.start();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final item = pending.all.single;
    expect(item.isVisitUpload, isTrue);
    expect(item.photoCount, 1);
    expect(item.data['title'], 'Vistoria de pragas');
  });

  test('repetir a importação não duplica nem troca o id', () async {
    await store.write('fila_visitas', [visit().toJson()]);
    await JsonQueueMigration(db, store).run();
    final first = Visit.fromJson((await local.all('visits')).single).id;
    await store.write('fila_visitas', [visit().toJson()]);

    await JsonQueueMigration(db, store).run();

    expect(await local.all('visits'), hasLength(1));
    expect(Visit.fromJson((await local.all('visits')).single).id, first);
    expect(await db.select(db.outboxEntries).get(), hasLength(2));
  });

  test('sem arquivo antigo não faz nada', () async {
    await JsonQueueMigration(db, store).run();

    expect(await db.select(db.localRecords).get(), isEmpty);
  });
}

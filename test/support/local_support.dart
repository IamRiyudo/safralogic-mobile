import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/local_data.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_engine.dart';

/// Banco do aparelho em memória, para teste de tela. Com [dio], cada gravação sobe
/// pelo motor real, como acontece com sinal: o teste vê os pedidos no backend falso.
class TestLocal {
  TestLocal({Dio? dio})
    : db = AppDatabase(
        DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
      ) {
    data = LocalData(
      database: () async => db,
      onWrite: () {
        writes++;
        // O envio corre solto, como no app; o que sobrar depois de fechar o banco é descartado.
        if (dio != null) {
          SyncEngine(db: db, dio: dio).upload().then<void>((_) {}, onError: (Object error) {
            if (!_closed) throw error;
          });
        }
      },
    );
  }

  final AppDatabase db;
  bool _closed = false;
  late final LocalData data;
  int writes = 0;

  /// Registro como se tivesse descido do servidor.
  Future<void> seed(
    String entity,
    Map<String, dynamic> json, {
    String? parentEntity,
    int? parentId,
  }) async {
    String? parent;
    if (parentEntity != null) {
      final row = await (db.select(db.localRecords)
            ..where((r) => r.entity.equals(parentEntity) & r.serverId.equals(parentId!)))
          .getSingle();
      parent = row.localId;
    }
    await db.into(db.localRecords).insert(
      LocalRecordsCompanion.insert(
        localId: newLocalId(),
        entity: entity,
        serverId: Value(json['id'] as int),
        parentLocalId: Value(parent),
        dataJson: jsonEncode(json),
        etag: Value('"${entity}_${json['id']}"'),
        updatedAt: DateTime(2026),
      ),
    );
  }

  /// A fila, em ordem.
  Future<List<OutboxEntry>> outbox() => (db.select(db.outboxEntries)
        ..orderBy([(e) => OrderingTerm.asc(e.seq)]))
      .get();

  Future<void> close() async {
    _closed = true;
    await db.close();
  }
}

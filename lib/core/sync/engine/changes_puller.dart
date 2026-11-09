import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';

import '../../api/api_client.dart';
import '../../db/app_database.dart';
import 'record_store.dart';
import 'sync_entities.dart';

enum PullOutcome { finished, offline }

/// Baixa o que mudou, entidade por entidade, de pai para filho. Sem sinal no meio,
/// retoma de onde parou: o cursor é gravado na mesma transação da página.
class ChangesPuller {
  ChangesPuller({
    required this._db,
    required this._dio,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final Dio _dio;
  final DateTime Function() _clock;

  static const _pageSize = 200;

  /// Teto de parâmetros por consulta com `IN`.
  static const _idChunk = 500;

  Future<PullOutcome> pullAll() async {
    for (final entity in syncEntities) {
      if (await _pullOrOffline(entity) == PullOutcome.offline) return PullOutcome.offline;
    }
    return PullOutcome.finished;
  }

  /// Só uma entidade: a tela que acompanha algo no servidor (o relatório em
  /// geração) não baixa as outras dez a cada volta.
  Future<PullOutcome> pullOne(String path) => _pullOrOffline(syncEntityOf(path));

  Future<PullOutcome> _pullOrOffline(SyncEntity entity) async {
    try {
      await _pull(entity);
      return PullOutcome.finished;
    } on DioException catch (e) {
      if (isNetworkError(e)) return PullOutcome.offline;
      rethrow;
    }
  }

  Future<void> _pull(SyncEntity entity) async {
    var hasMore = true;
    // Sem cursor, a entidade vem inteira: o que não vier foi excluído no servidor.
    Set<int>? fullReload = await _cursorOf(entity.path) == null ? {} : null;
    while (hasMore) {
      final cursor = await _cursorOf(entity.path);
      final Response<Map<String, dynamic>> response;
      try {
        response = await _dio.get<Map<String, dynamic>>(
          '/sync/changes/${entity.path}',
          queryParameters: {'limit': _pageSize, 'cursor': ?cursor},
        );
      } on DioException catch (e) {
        // Cursor velho demais: recarrega só esta entidade, sem tocar na fila.
        if (e.response?.statusCode == 410 && fullReload == null) {
          await _clearCursor(entity.path);
          fullReload = {};
          continue;
        }
        rethrow;
      }
      final page = response.data!;
      final items = (page['items'] as List).cast<Map<String, dynamic>>();
      final deleted = (page['deletedIds'] as List? ?? const []).cast<int>();
      hasMore = page['hasMore'] as bool? ?? false;
      fullReload?.addAll(items.map((i) => i['id'] as int));
      final etags = (page['etags'] as Map?)?.cast<String, dynamic>() ?? const {};
      await _db.transaction(() async {
        await _applyPage(entity, items, deleted, etags);
        await _saveCursor(entity.path, page['nextCursor'] as String?);
        if (!hasMore && fullReload != null) await _dropMissing(entity, fullReload);
      });
    }
  }

  /// Lê tudo o que a página precisa de uma vez e grava em lote: a transação curta
  /// libera as telas, que leem o mesmo banco enquanto a descida roda.
  Future<void> _applyPage(
    SyncEntity entity,
    List<Map<String, dynamic>> items,
    List<int> deleted,
    Map<String, dynamic> etags,
  ) async {
    final existing = await _byServerIds(entity.path, {
      ...items.map((i) => i['id'] as int),
      ...deleted,
    });
    final pending = await _withPending(existing.values.map((r) => r.localId));
    final parents = await _parentsOf(entity, items);

    await _db.batch((batch) {
      for (final item in items) {
        final serverId = item['id'] as int;
        final row = existing[serverId];
        // Dado baixado nunca passa por cima de edição que ainda não subiu.
        if (row != null && pending.contains(row.localId)) continue;
        final dataJson = jsonEncode(item);
        final parent = parents[item[entity.parentKey]];
        final etag = etags['$serverId'] as String?;
        // A janela do cursor reentrega o que mudou há pouco: nada a gravar.
        if (row != null &&
            !row.deleted &&
            row.dataJson == dataJson &&
            row.parentLocalId == parent &&
            row.etag == etag) {
          continue;
        }
        final columns = RecordColumns(entity, item);
        batch.insert(
          _db.localRecords,
          LocalRecordsCompanion.insert(
            localId: row?.localId ?? newLocalId(),
            entity: entity.path,
            serverId: Value(serverId),
            tempId: Value(row?.tempId),
            parentLocalId: Value(parent),
            day: Value(columns.day),
            sortKey: Value(columns.sortKey),
            searchText: Value(columns.searchText),
            dataJson: dataJson,
            etag: Value(etag),
            // Filho escondido por uma exclusão que espera envio continua escondido.
            deleted: Value(row?.deleted ?? false),
            updatedAt: _clock(),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
      for (final id in deleted) {
        final row = existing[id];
        if (row == null || pending.contains(row.localId)) continue;
        batch.deleteWhere(_db.localRecords, (r) => r.localId.equals(row.localId));
      }
    });
  }

  /// Depois de recarregar do zero, o que não veio foi excluído no servidor. Fica o
  /// que tem envio pendente e o que nunca subiu.
  Future<void> _dropMissing(SyncEntity entity, Set<int> received) async {
    final table = _db.localRecords;
    final query = _db.selectOnly(table)
      ..addColumns([table.localId, table.serverId])
      ..where(table.entity.equals(entity.path) & table.serverId.isNotNull());
    final rows = await query.get();
    final missing = [
      for (final row in rows)
        if (!received.contains(row.read(table.serverId))) row.read(table.localId)!,
    ];
    final pending = await _withPending(missing);
    final doomed = missing.where((id) => !pending.contains(id)).toList();
    for (var start = 0; start < doomed.length; start += _idChunk) {
      final end = (start + _idChunk).clamp(0, doomed.length);
      final chunk = doomed.sublist(start, end);
      await (_db.delete(table)..where((r) => r.localId.isIn(chunk))).go();
    }
  }

  Future<Map<Object?, String>> _parentsOf(
    SyncEntity entity,
    List<Map<String, dynamic>> items,
  ) async {
    final path = entity.parentPath;
    if (path == null) return const {};
    final ids = items.map((i) => i[entity.parentKey]).whereType<int>().toSet();
    final rows = await _byServerIds(path, ids);
    return {for (final row in rows.entries) row.key: row.value.localId};
  }

  Future<Map<int, LocalRecord>> _byServerIds(String entity, Set<int> ids) async {
    final found = <int, LocalRecord>{};
    final list = ids.toList();
    for (var start = 0; start < list.length; start += _idChunk) {
      final end = (start + _idChunk).clamp(0, list.length);
      final chunk = list.sublist(start, end);
      final rows = await (_db.select(_db.localRecords)
            ..where((r) => r.entity.equals(entity) & r.serverId.isIn(chunk)))
          .get();
      for (final row in rows) {
        found[row.serverId!] = row;
      }
    }
    return found;
  }

  /// Dos registros dados, os que têm pedido na fila.
  Future<Set<String>> _withPending(Iterable<String> localIds) async {
    final wanted = localIds.toSet();
    if (wanted.isEmpty) return const {};
    final outbox = _db.outboxEntries;
    final query = _db.selectOnly(outbox, distinct: true)..addColumns([outbox.localId]);
    final rows = await query.get();
    return rows.map((row) => row.read(outbox.localId)!).where(wanted.contains).toSet();
  }

  Future<String?> _cursorOf(String entity) async {
    final row = await (_db.select(_db.syncCursors)..where((c) => c.entity.equals(entity)))
        .getSingleOrNull();
    return row?.cursor;
  }

  Future<void> _clearCursor(String entity) => _saveCursor(entity, null);

  Future<void> _saveCursor(String entity, String? cursor) =>
      _db.into(_db.syncCursors).insertOnConflictUpdate(
        SyncCursorsCompanion.insert(
          entity: entity,
          cursor: Value(cursor),
          syncedAt: Value(_clock()),
        ),
      );
}

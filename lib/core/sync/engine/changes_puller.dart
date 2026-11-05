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

  Future<PullOutcome> pullAll() async {
    for (final entity in syncEntities) {
      try {
        await _pull(entity);
      } on DioException catch (e) {
        if (isNetworkError(e)) return PullOutcome.offline;
        rethrow;
      }
    }
    return PullOutcome.finished;
  }

  Future<void> _pull(SyncEntity entity) async {
    var hasMore = true;
    Set<int>? fullReload;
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
      await _db.transaction(() async {
        for (final item in items) {
          await _apply(entity, item);
        }
        for (final id in deleted) {
          await _remove(entity, id);
        }
        await _saveCursor(entity.path, page['nextCursor'] as String?);
        if (!hasMore && fullReload != null) await _dropMissing(entity, fullReload);
      });
    }
  }

  /// Dado baixado nunca passa por cima de edição que ainda não subiu.
  Future<void> _apply(SyncEntity entity, Map<String, dynamic> item) async {
    final serverId = item['id'] as int;
    final existing = await _byServerId(entity.path, serverId);
    if (existing != null && await _hasPending(existing.localId)) return;

    final parent = await _parentOf(entity, item);
    final columns = LocalRecordsCompanion(
      parentLocalId: Value(parent),
      day: Value(_day(entity, item)),
      sortKey: Value(_text(entity.sortKey, item)),
      searchText: Value(_search(entity, item)),
      dataJson: Value(jsonEncode(item)),
      deleted: const Value(false),
      updatedAt: Value(_clock()),
    );
    if (existing != null) {
      await (_db.update(_db.localRecords)..where((r) => r.localId.equals(existing.localId)))
          .write(columns);
      return;
    }
    await _db.into(_db.localRecords).insert(
      columns.copyWith(
        localId: Value(newLocalId()),
        entity: Value(entity.path),
        serverId: Value(serverId),
      ),
    );
  }

  Future<void> _remove(SyncEntity entity, int serverId) async {
    final existing = await _byServerId(entity.path, serverId);
    if (existing == null || await _hasPending(existing.localId)) return;
    await (_db.delete(_db.localRecords)..where((r) => r.localId.equals(existing.localId))).go();
  }

  /// Depois de recarregar do zero, o que não veio foi excluído no servidor. Fica o
  /// que tem envio pendente e o que nunca subiu.
  Future<void> _dropMissing(SyncEntity entity, Set<int> received) async {
    final rows = await (_db.select(_db.localRecords)
          ..where((r) => r.entity.equals(entity.path) & r.serverId.isNotNull()))
        .get();
    for (final row in rows) {
      if (received.contains(row.serverId)) continue;
      if (await _hasPending(row.localId)) continue;
      await (_db.delete(_db.localRecords)..where((r) => r.localId.equals(row.localId))).go();
    }
  }

  Future<String?> _parentOf(SyncEntity entity, Map<String, dynamic> item) async {
    final path = entity.parentPath;
    final id = entity.parentKey == null ? null : item[entity.parentKey];
    if (path == null || id is! int) return null;
    return (await _byServerId(path, id))?.localId;
  }

  Future<LocalRecord?> _byServerId(String entity, int serverId) =>
      (_db.select(_db.localRecords)
            ..where((r) => r.entity.equals(entity) & r.serverId.equals(serverId)))
          .getSingleOrNull();

  Future<bool> _hasPending(String localId) async {
    final found = await (_db.select(_db.outboxEntries)
          ..where((e) => e.localId.equals(localId))
          ..limit(1))
        .get();
    return found.isNotEmpty;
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

  DateTime? _day(SyncEntity entity, Map<String, dynamic> item) {
    final raw = entity.dayKey == null ? null : item[entity.dayKey];
    return raw is String ? DateTime.tryParse(raw) : null;
  }

  String? _text(String? key, Map<String, dynamic> item) {
    final raw = key == null ? null : item[key];
    return raw is String ? searchable(raw) : null;
  }

  String? _search(SyncEntity entity, Map<String, dynamic> item) {
    final parts = entity.searchKeys.map((k) => item[k]).whereType<String>();
    return parts.isEmpty ? null : searchable(parts.join(' '));
  }
}

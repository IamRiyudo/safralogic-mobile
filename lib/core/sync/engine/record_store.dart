import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';

import '../../db/app_database.dart';

/// Pedido ao servidor. Um texto `@local:<id>` no caminho ou no corpo aponta para
/// um registro do aparelho e vira o id real na hora do envio.
class SyncRequest {
  const SyncRequest({
    required this.method,
    required this.path,
    this.body,
    this.filePath,
  });

  factory SyncRequest.fromJson(Map<String, dynamic> json) => SyncRequest(
    method: json['method'] as String,
    path: json['path'] as String,
    body: json['body'] as Map<String, dynamic>?,
    filePath: json['filePath'] as String?,
  );

  final String method;
  final String path;
  final Map<String, dynamic>? body;

  /// Arquivo do aparelho enviado como multipart (foto, laudo).
  final String? filePath;

  Map<String, dynamic> toJson() => {
    'method': method,
    'path': path,
    if (body != null) 'body': body,
    if (filePath != null) 'filePath': filePath,
  };

  SyncRequest withBody(Map<String, dynamic> next) =>
      SyncRequest(method: method, path: path, body: next, filePath: filePath);
}

/// Referência a um registro do aparelho dentro de um pedido.
String localRef(String localId) => '@local:$localId';

final _localRef = RegExp(r'@local:([0-9a-f-]{36})');

/// Registros do aparelho citados no caminho e no corpo de um pedido.
Set<String> referencedLocalIds(SyncRequest request) => _localRef
    .allMatches('${request.path} ${jsonEncode(request.body)}')
    .map((m) => m.group(1)!)
    .toSet();

/// Identificador local: UUID v4.
String newLocalId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// O que a tela grava: o dado e o pedido entram juntos, na mesma transação.
class RecordStore {
  RecordStore(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Cria no aparelho. Devolve o id local, que a tela usa para referenciar.
  Future<String> create({
    required String entity,
    required Map<String, dynamic> data,
    required SyncRequest request,
    String? parentLocalId,
    DateTime? day,
    String? sortKey,
    String? searchText,
    String? localId,
  }) async {
    final id = localId ?? newLocalId();
    await _db.transaction(() async {
      await _db.into(_db.localRecords).insert(
        LocalRecordsCompanion.insert(
          localId: id,
          entity: entity,
          parentLocalId: Value(parentLocalId),
          day: Value(day),
          sortKey: Value(sortKey),
          searchText: Value(searchText),
          dataJson: jsonEncode(data),
          updatedAt: _clock(),
        ),
      );
      await _enqueue(entity: entity, localId: id, kind: 'create', request: request);
    });
    return id;
  }

  /// Altera um registro. Registro ainda não enviado leva a mudança no próprio
  /// pedido pendente; duas edições seguidas viram um pedido só.
  Future<void> update({
    required String localId,
    required Map<String, dynamic> data,
    required SyncRequest request,
    String? kind,
    DateTime? day,
    String? sortKey,
    String? searchText,
  }) async {
    await _db.transaction(() async {
      final record = await _record(localId);
      final pending = await _pendingOf(localId);
      final baseJson = record.dataJson;
      await _writeData(record, data, day: day, sortKey: sortKey, searchText: searchText);

      final mergeable = pending.where(
        (e) => e.state == OutboxStates.pending && _absorbs(e, request, kind ?? 'update'),
      );
      if (mergeable.isNotEmpty) {
        final entry = mergeable.last;
        final current = SyncRequest.fromJson(_map(entry.payloadJson));
        await _setPayload(
          entry.seq,
          current.withBody({...?current.body, ...?request.body}),
        );
        return;
      }
      await _enqueue(
        entity: record.entity,
        localId: localId,
        kind: kind ?? 'update',
        request: request,
        baseJson: baseJson,
        baseEtag: record.etag,
      );
    });
  }

  /// Exclui. Registro que nunca subiu some sem chamar o servidor, com seus pedidos.
  Future<void> delete({
    required String localId,
    required SyncRequest request,
  }) async {
    await _db.transaction(() async {
      final record = await _record(localId);
      if (record.serverId == null) {
        await (_db.delete(_db.outboxEntries)..where((e) => e.localId.equals(localId))).go();
        await (_db.delete(_db.localRecords)..where((r) => r.localId.equals(localId))).go();
        return;
      }
      await (_db.update(_db.localRecords)..where((r) => r.localId.equals(localId))).write(
        LocalRecordsCompanion(deleted: const Value(true), updatedAt: Value(_clock())),
      );
      await _enqueue(
        entity: record.entity,
        localId: localId,
        kind: 'delete',
        request: request,
        baseEtag: record.etag,
      );
    });
  }

  /// Registra um pedido ligado a um registro sem mudar o dado: a foto, por exemplo.
  Future<void> enqueueFor({
    required String localId,
    required String kind,
    required SyncRequest request,
  }) async {
    final record = await _record(localId);
    await _enqueue(entity: record.entity, localId: localId, kind: kind, request: request);
  }

  bool _absorbs(OutboxEntry entry, SyncRequest request, String kind) {
    if (entry.kind == 'create' && kind == 'update') return true;
    final current = SyncRequest.fromJson(_map(entry.payloadJson));
    return entry.kind == kind && kind == 'update' &&
        current.path == request.path && current.method == request.method;
  }

  Future<void> _writeData(
    LocalRecord record,
    Map<String, dynamic> data, {
    DateTime? day,
    String? sortKey,
    String? searchText,
  }) async {
    await (_db.update(_db.localRecords)..where((r) => r.localId.equals(record.localId))).write(
      LocalRecordsCompanion(
        dataJson: Value(jsonEncode(data)),
        day: day == null ? const Value.absent() : Value(day),
        sortKey: sortKey == null ? const Value.absent() : Value(sortKey),
        searchText: searchText == null ? const Value.absent() : Value(searchText),
        updatedAt: Value(_clock()),
      ),
    );
  }

  Future<void> _setPayload(int seq, SyncRequest request) async {
    await (_db.update(_db.outboxEntries)..where((e) => e.seq.equals(seq))).write(
      OutboxEntriesCompanion(payloadJson: Value(jsonEncode(request.toJson()))),
    );
  }

  Future<void> _enqueue({
    required String entity,
    required String localId,
    required String kind,
    required SyncRequest request,
    String? baseJson,
    String? baseEtag,
  }) async {
    await _db.into(_db.outboxEntries).insert(
      OutboxEntriesCompanion.insert(
        opId: newLocalId(),
        entity: entity,
        localId: localId,
        kind: kind,
        payloadJson: jsonEncode(request.toJson()),
        baseJson: Value(baseJson),
        baseEtag: Value(baseEtag),
        createdAt: _clock(),
      ),
    );
  }

  Future<LocalRecord> _record(String localId) =>
      (_db.select(_db.localRecords)..where((r) => r.localId.equals(localId))).getSingle();

  Future<List<OutboxEntry>> _pendingOf(String localId) =>
      (_db.select(_db.outboxEntries)
            ..where((e) => e.localId.equals(localId))
            ..orderBy([(e) => OrderingTerm.asc(e.seq)]))
          .get();

  static Map<String, dynamic> _map(String json) =>
      jsonDecode(json) as Map<String, dynamic>;
}

/// Situação de um pedido na fila.
abstract final class OutboxStates {
  static const pending = 'pending';
  static const blocked = 'blocked';
  static const conflict = 'conflict';
}

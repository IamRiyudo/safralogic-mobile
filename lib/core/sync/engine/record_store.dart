import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';

import '../../db/app_database.dart';
import '../../uuid.dart';

/// Pedido ao servidor. Um texto `@local:<id>` no caminho ou no corpo aponta para
/// um registro do aparelho e vira o id real na hora do envio.
class SyncRequest {
  const SyncRequest({
    required this.method,
    required this.path,
    this.body,
    this.filePath,
    this.deleteFileAfterSend = false,
    this.waitSeconds,
  });

  factory SyncRequest.fromJson(Map<String, dynamic> json) => SyncRequest(
    method: json['method'] as String,
    path: json['path'] as String,
    body: json['body'] as Map<String, dynamic>?,
    filePath: json['filePath'] as String?,
    deleteFileAfterSend: json['deleteFileAfterSend'] as bool? ?? false,
    waitSeconds: json['waitSeconds'] as int?,
  );

  final String method;
  final String path;
  final Map<String, dynamic>? body;

  /// Arquivo do aparelho enviado como multipart (foto, laudo).
  final String? filePath;

  /// A foto da visita sai do aparelho ao subir; o PDF do laudo fica para abrir.
  final bool deleteFileAfterSend;

  /// Espera pela resposta, para pedido demorado de propósito, como gerar relatório
  /// com IA. Sem isso, a espera curta do app seria lida como falta de sinal, e o
  /// pedido voltaria a cada rodada.
  final int? waitSeconds;

  Map<String, dynamic> toJson() => {
    'method': method,
    'path': path,
    if (body != null) 'body': body,
    if (filePath != null) 'filePath': filePath,
    if (deleteFileAfterSend) 'deleteFileAfterSend': true,
    'waitSeconds': ?waitSeconds,
  };

  SyncRequest withBody(Map<String, dynamic> next) => SyncRequest(
    method: method,
    path: path,
    body: next,
    filePath: filePath,
    deleteFileAfterSend: deleteFileAfterSend,
    waitSeconds: waitSeconds,
  );

  /// O mesmo pedido com chave nova: o servidor só recusa de forma definitiva o que
  /// não criou, e a chave antiga pode ter sido recusada por já ser de outro registro.
  SyncRequest withNewKey() {
    final current = body;
    if (current == null || !current.containsKey('clientRequestId')) return this;
    return withBody({...current, 'clientRequestId': newUuid()});
  }

  /// O mesmo pedido, com as referências trocadas pelo id do servidor.
  SyncRequest withServerIds(Map<String, int> known) => SyncRequest(
    method: method,
    path: path.replaceAllMapped(
      _localRef,
      (match) => '${known[match.group(1)!]}',
    ),
    body: body == null ? null : _swap(body!, known) as Map<String, dynamic>,
    filePath: filePath,
    deleteFileAfterSend: deleteFileAfterSend,
    waitSeconds: waitSeconds,
  );

  static Object? _swap(Object? value, Map<String, int> known) {
    if (value is Map<String, dynamic>) {
      return value.map((k, v) => MapEntry(k, _swap(v, known)));
    }
    if (value is List) return value.map((v) => _swap(v, known)).toList();
    if (value is String) {
      final whole = _localRef.matchAsPrefix(value);
      if (whole != null && whole.end == value.length) return known[whole.group(1)!];
    }
    return value;
  }
}

/// Referência a um registro do aparelho dentro de um pedido.
String localRef(String localId) => '@local:$localId';

final _localRef = RegExp(r'@local:([0-9a-f-]{36})');

/// Registros do aparelho citados no caminho e no corpo de um pedido.
Set<String> referencedLocalIds(SyncRequest request) => _localRef
    .allMatches('${request.path} ${jsonEncode(request.body)}')
    .map((m) => m.group(1)!)
    .toSet();

/// Identificador local do registro.
String newLocalId() => newUuid();

/// Id das telas para o que nasceu no aparelho: negativo para nunca cruzar com id do
/// servidor, e dentro dos 53 bits do JSON.
int newTempId() {
  final random = Random.secure();
  return -(1 + random.nextInt(1 << 31) * (1 << 20) + random.nextInt(1 << 20));
}

/// Tudo o que está abaixo de um registro, filho, neto e adiante.
Future<List<String>> descendantsOf(AppDatabase db, String localId) async {
  final found = <String>[];
  var level = [localId];
  while (level.isNotEmpty) {
    final parents = level;
    final rows = await (db.select(db.localRecords)
          ..where((r) => r.parentLocalId.isIn(parents)))
        .get();
    level = rows.map((r) => r.localId).toList();
    found.addAll(level);
  }
  return found;
}

/// O servidor confirmou a exclusão: some o que sobrou do registro e, em cascata,
/// tudo o que estava abaixo dele, cópia do aparelho e fila.
Future<void> dropDeleted(AppDatabase db, String localId) async {
  final ids = [localId, ...await descendantsOf(db, localId)];
  await db.transaction(() async {
    await (db.delete(db.outboxEntries)..where((e) => e.localId.isIn(ids))).go();
    await (db.delete(db.localRecords)..where((r) => r.localId.isIn(ids))).go();
  });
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
    int? tempId,
  }) async {
    final id = localId ?? newLocalId();
    await _db.transaction(() async {
      await _db.into(_db.localRecords).insert(
        LocalRecordsCompanion.insert(
          localId: id,
          entity: entity,
          tempId: Value(tempId),
          parentLocalId: Value(parentLocalId),
          day: Value(day),
          sortKey: Value(sortKey),
          searchText: Value(searchText),
          dataJson: jsonEncode(data),
          updatedAt: _clock(),
        ),
      );
      await _enqueue(entity: entity, localId: id, kind: OutboxKinds.create, request: request);
    });
    return id;
  }

  /// Altera um registro. Registro ainda não enviado leva a mudança no próprio
  /// pedido pendente; duas edições seguidas viram um pedido só. Criação recusada
  /// também absorve: a edição é a correção da pessoa, e o pedido volta a tentar.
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
        (e) =>
            (e.state == OutboxStates.pending || e.kind == OutboxKinds.create) &&
            // Criação que pode ter sido gravada não leva a edição: o reenvio com a
            // mesma chave devolve o registro antigo e a correção sumiria.
            !(e.kind == OutboxKinds.create && e.maybeCreated) &&
            _absorbs(e, request, kind ?? OutboxKinds.update),
      );
      if (mergeable.isNotEmpty) {
        final entry = mergeable.last;
        final current = SyncRequest.fromJson(_map(entry.payloadJson));
        final merged = current.withBody({...?current.body, ...?request.body});
        if (entry.state == OutboxStates.pending) {
          await _setPayload(entry.seq, merged);
          return;
        }
        await (_db.update(_db.outboxEntries)..where((e) => e.seq.equals(entry.seq))).write(
          OutboxEntriesCompanion(
            state: const Value(OutboxStates.pending),
            lastError: const Value(null),
            attempts: const Value(0),
            payloadJson: Value(jsonEncode(merged.toJson())),
          ),
        );
        return;
      }
      await _enqueue(
        entity: record.entity,
        localId: localId,
        kind: kind ?? OutboxKinds.update,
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
        kind: OutboxKinds.delete,
        request: request,
        baseEtag: record.etag,
      );
    });
  }

  /// Exclui o registro e tudo o que está abaixo dele, como o servidor faz em cascata.
  /// Vale um pedido só, o da raiz. Filho que nunca subiu some junto, com a fila dele:
  /// sem o pai, o envio dele nunca poderia acontecer.
  Future<void> deleteTree({
    required String localId,
    required SyncRequest request,
  }) async {
    await _db.transaction(() async {
      final descendants = await descendantsOf(_db, localId);
      final root = await _record(localId);
      if (root.serverId == null) {
        // Nada nunca subiu: a raiz some com a fila e os filhos também.
        await (_db.delete(_db.outboxEntries)..where((e) => e.localId.isIn(descendants))).go();
        await (_db.delete(_db.localRecords)..where((r) => r.localId.isIn(descendants))).go();
      } else {
        // Os filhos só se escondem. O pedido deles fica na fila: se a pessoa
        // desistir da exclusão, tudo volta; se o servidor confirmar, o motor os
        // apaga ([dropDeleted]).
        await (_db.update(_db.localRecords)..where((r) => r.localId.isIn(descendants))).write(
          LocalRecordsCompanion(deleted: const Value(true), updatedAt: Value(_clock())),
        );
      }
      await delete(localId: localId, request: request);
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
    if (entry.kind == OutboxKinds.create && kind == OutboxKinds.update) return true;
    final current = SyncRequest.fromJson(_map(entry.payloadJson));
    return entry.kind == kind && kind == OutboxKinds.update &&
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

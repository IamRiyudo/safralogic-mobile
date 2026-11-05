import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';

import '../../api/api_client.dart';
import '../../db/app_database.dart';
import '../send_errors.dart';
import 'record_store.dart';
import 'three_way_merge.dart';

/// Como terminou uma rodada de envio.
enum UploadOutcome { finished, offline, serverUnavailable }

/// Sobe a fila do aparelho, em ordem. Um pedido recusado para só o que depende
/// dele; sem sinal, a rodada para e continua na próxima.
class SyncEngine {
  SyncEngine({
    required this._db,
    required this._dio,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final Dio _dio;
  final DateTime Function() _clock;

  /// Depois de 412, tenta de novo a junção sem esperar a próxima rodada; o limite
  /// impede laço se o registro mudar sem parar no servidor.
  static const _maxMergeRetries = 3;

  Future<UploadOutcome> upload() async {
    final held = <String>{};
    final entries = await (_db.select(_db.outboxEntries)
          ..orderBy([(e) => OrderingTerm.asc(e.seq)]))
        .get();

    for (final entry in entries) {
      if (entry.state != OutboxStates.pending) {
        held.add(entry.localId);
        continue;
      }
      final request = SyncRequest.fromJson(
        jsonDecode(entry.payloadJson) as Map<String, dynamic>,
      );
      final refs = referencedLocalIds(request);
      if (held.contains(entry.localId) || refs.any(held.contains)) {
        held.add(entry.localId);
        continue;
      }
      final resolved = await _resolve(request);
      if (resolved == null) {
        held.add(entry.localId);
        continue;
      }
      final outcome = await _send(entry, request, resolved, held);
      if (outcome != null) return outcome;
    }
    return UploadOutcome.finished;
  }

  /// Devolve o resultado só quando a rodada precisa parar.
  Future<UploadOutcome?> _send(
    OutboxEntry entry,
    SyncRequest request,
    SyncRequest resolved,
    Set<String> held, {
    int attempt = 0,
  }) async {
    try {
      final response = await _dio.request<dynamic>(
        resolved.path,
        data: await _bodyOf(resolved),
        options: Options(
          method: resolved.method,
          headers: {'If-Match': ?entry.baseEtag},
        ),
      );
      await _confirm(entry, response);
      await _deleteSentFile(entry.kind, request.filePath);
      return null;
    } on DioException catch (e) {
      if (isNetworkError(e)) return UploadOutcome.offline;
      final status = e.response?.statusCode;
      if (status == 412 && attempt < _maxMergeRetries) {
        return _reconcile(entry, request, resolved, held, attempt);
      }
      if (isPermanentRejection(status)) {
        await _hold(entry, OutboxStates.blocked, serverMessage(e));
        held.add(entry.localId);
        return null;
      }
      await _noteFailure(entry, serverMessage(e));
      return UploadOutcome.serverUnavailable;
    }
  }

  /// Outra pessoa mudou o registro: junta o que der; o resto vira conflito.
  Future<UploadOutcome?> _reconcile(
    OutboxEntry entry,
    SyncRequest request,
    SyncRequest resolved,
    Set<String> held,
    int attempt,
  ) async {
    final Response<dynamic> current;
    try {
      current = await _dio.get<dynamic>(resolved.path);
    } on DioException catch (e) {
      if (isNetworkError(e)) return UploadOutcome.offline;
      await _hold(entry, OutboxStates.blocked, serverMessage(e));
      held.add(entry.localId);
      return null;
    }
    final server = current.data as Map<String, dynamic>;
    final etag = current.headers.value('etag');
    final base = entry.baseJson == null
        ? const <String, dynamic>{}
        : jsonDecode(entry.baseJson!) as Map<String, dynamic>;
    final result = threeWayMerge(
      base: base,
      local: request.body ?? const {},
      server: server,
    );
    if (!result.clean) {
      await _db.transaction(() async {
        await _db.into(_db.conflictEntries).insert(
          ConflictEntriesCompanion.insert(
            entity: entry.entity,
            localId: entry.localId,
            baseJson: Value(entry.baseJson),
            localJson: jsonEncode(request.body ?? const {}),
            serverJson: jsonEncode(server),
            createdAt: _clock(),
          ),
        );
        await _hold(entry, OutboxStates.conflict, null, etag: etag);
      });
      held.add(entry.localId);
      return null;
    }
    final merged = request.withBody(result.merged);
    final next = entry.copyWith(
      baseEtag: Value(etag),
      baseJson: Value(jsonEncode(server)),
      payloadJson: jsonEncode(merged.toJson()),
    );
    await (_db.update(_db.outboxEntries)..where((e) => e.seq.equals(entry.seq))).write(
      OutboxEntriesCompanion(
        baseEtag: Value(etag),
        baseJson: Value(next.baseJson),
        payloadJson: Value(next.payloadJson),
      ),
    );
    final again = await _resolve(merged);
    if (again == null) {
      held.add(entry.localId);
      return null;
    }
    return _send(next, merged, again, held, attempt: attempt + 1);
  }

  /// Troca as referências locais pelo id do servidor. Devolve nada se alguma
  /// ainda não tiver id: o pedido espera.
  Future<SyncRequest?> _resolve(SyncRequest request) async {
    final ids = referencedLocalIds(request);
    if (ids.isEmpty) return request;
    final rows = await (_db.select(_db.localRecords)
          ..where((r) => r.localId.isIn(ids)))
        .get();
    final known = {
      for (final row in rows)
        if (row.serverId != null) row.localId: row.serverId!,
    };
    if (known.length != ids.length) return null;

    String path = request.path;
    known.forEach((local, server) {
      path = path.replaceAll(localRef(local), '$server');
    });
    return SyncRequest(
      method: request.method,
      path: path,
      body: request.body == null ? null : _swap(request.body!, known) as Map<String, dynamic>,
      filePath: request.filePath,
    );
  }

  Object? _swap(Object? value, Map<String, int> known) {
    if (value is Map<String, dynamic>) {
      return value.map((k, v) => MapEntry(k, _swap(v, known)));
    }
    if (value is List) return value.map((v) => _swap(v, known)).toList();
    if (value is String && value.startsWith('@local:')) {
      return known[value.substring('@local:'.length)];
    }
    return value;
  }

  Future<Object?> _bodyOf(SyncRequest request) async {
    final file = request.filePath;
    if (file == null) return request.body;
    return FormData.fromMap({
      ...?request.body,
      'file': await MultipartFile.fromFile(file, filename: file.split('/').last),
    });
  }

  /// O servidor confirmou: guarda o id real e o dado oficial, e tira da fila.
  Future<void> _confirm(OutboxEntry entry, Response<dynamic> response) async {
    final data = response.data;
    final etag = response.headers.value('etag');
    await _db.transaction(() async {
      await (_db.delete(_db.outboxEntries)..where((e) => e.seq.equals(entry.seq))).go();
      if (entry.kind == 'delete') {
        await (_db.delete(_db.localRecords)..where((r) => r.localId.equals(entry.localId))).go();
        return;
      }
      if (data is! Map<String, dynamic>) return;
      final serverId = data['id'] is int ? data['id'] as int : null;
      if (serverId != null) await _absorbDownloadedCopy(entry, serverId);
      await (_db.update(_db.localRecords)..where((r) => r.localId.equals(entry.localId))).write(
        LocalRecordsCompanion(
          serverId: serverId == null ? const Value.absent() : Value(serverId),
          dataJson: Value(jsonEncode(data)),
          etag: etag == null ? const Value.absent() : Value(etag),
          updatedAt: Value(_clock()),
        ),
      );
    });
  }

  /// A foto já está no servidor. O PDF do laudo fica: a pessoa ainda pode abri-lo.
  Future<void> _deleteSentFile(String kind, String? path) async {
    if (kind != 'photo' || path == null) return;
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  /// A resposta de uma criação pode se perder depois de o servidor gravar. Aí a
  /// descida traz o mesmo registro numa linha nova, e o reenvio devolve o mesmo id.
  /// Fica a linha local, que tem a fila; os filhos da cópia passam para ela.
  Future<void> _absorbDownloadedCopy(OutboxEntry entry, int serverId) async {
    final copy = await (_db.select(_db.localRecords)
          ..where(
            (r) =>
                r.entity.equals(entry.entity) &
                r.serverId.equals(serverId) &
                r.localId.equals(entry.localId).not(),
          ))
        .getSingleOrNull();
    if (copy == null) return;
    await (_db.update(_db.localRecords)
          ..where((r) => r.parentLocalId.equals(copy.localId)))
        .write(LocalRecordsCompanion(parentLocalId: Value(entry.localId)));
    await (_db.delete(_db.localRecords)..where((r) => r.localId.equals(copy.localId))).go();
  }

  Future<void> _hold(OutboxEntry entry, String state, String? error, {String? etag}) async {
    await (_db.update(_db.outboxEntries)..where((e) => e.seq.equals(entry.seq))).write(
      OutboxEntriesCompanion(
        state: Value(state),
        lastError: Value(error),
        attempts: Value(entry.attempts + 1),
        baseEtag: etag == null ? const Value.absent() : Value(etag),
      ),
    );
  }

  Future<void> _noteFailure(OutboxEntry entry, String error) async {
    await (_db.update(_db.outboxEntries)..where((e) => e.seq.equals(entry.seq))).write(
      OutboxEntriesCompanion(
        lastError: Value(error),
        attempts: Value(entry.attempts + 1),
      ),
    );
  }
}

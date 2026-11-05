import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';

import '../../api/api_client.dart';
import '../../db/app_database.dart';
import '../send_errors.dart';
import 'record_store.dart';
import 'sync_entities.dart';
import 'three_way_merge.dart';

/// Como terminou uma rodada de envio.
enum UploadOutcome { finished, offline, serverUnavailable }

/// O que aconteceu com um pedido: seguir, segurar os que dependem dele ou parar.
enum _Step { sent, held, skipped, offline, serverUnavailable }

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

  /// Erro 5xx ou 408/429 repetido: depois de tantas rodadas o pedido para com erro
  /// visível, para não prender o envio e a descida do aparelho inteiro. Cinco rodadas
  /// são ~2,5 min no relógio de 30 s: cobre um deploy do servidor sem esconder um
  /// defeito fixo.
  static const _maxServerFailures = 5;

  Future<UploadOutcome> upload() async {
    final held = <String>{};
    final seqs = (await (_db.select(_db.outboxEntries)
              ..orderBy([(e) => OrderingTerm.asc(e.seq)]))
            .get())
        .map((e) => e.seq)
        .toList();

    for (final seq in seqs) {
      // Relê o pedido na hora de enviar: a pessoa pode ter editado durante a rodada.
      final entry = await (_db.select(_db.outboxEntries)..where((e) => e.seq.equals(seq)))
          .getSingleOrNull();
      if (entry == null) continue;
      switch (await _process(entry, held)) {
        case _Step.sent:
          break;
        case _Step.held:
          held.add(entry.localId);
        case _Step.skipped:
          break;
        case _Step.offline:
          return UploadOutcome.offline;
        case _Step.serverUnavailable:
          return UploadOutcome.serverUnavailable;
      }
    }
    return UploadOutcome.finished;
  }

  Future<_Step> _process(OutboxEntry listed, Set<String> held) async {
    // A lista foi lida antes da rodada: o pedido pode ter ganho o ETag novo de um
    // pedido anterior do mesmo registro, ou ter saído da fila.
    final entry = await (_db.select(_db.outboxEntries)
          ..where((e) => e.seq.equals(listed.seq)))
        .getSingleOrNull();
    if (entry == null) return _Step.sent;
    if (entry.kind != OutboxKinds.delete && await _isHidden(entry.localId)) {
      // Registro escondido por uma exclusão que espera envio: o pedido fica guardado,
      // para voltar se a exclusão for descartada, e sai quando o servidor confirmar.
      // Não segura o resto do registro: a própria exclusão precisa subir.
      return _Step.skipped;
    }
    if (entry.state != OutboxStates.pending) return _Step.held;
    final request = SyncRequest.fromJson(
      jsonDecode(entry.payloadJson) as Map<String, dynamic>,
    );
    if (held.contains(entry.localId) || referencedLocalIds(request).any(held.contains)) {
      return _Step.held;
    }
    final resolved = await _resolve(request);
    if (resolved == null) {
      // Só para com erro se o registro citado não existe mais; se ele só espera
      // subir, o pedido espera junto.
      final ids = referencedLocalIds(request);
      final existing = await (_db.select(_db.localRecords)..where((r) => r.localId.isIn(ids))).get();
      if (existing.length == ids.length) return _Step.held;
      await _hold(
        entry,
        OutboxStates.blocked,
        'O registro a que este envio se refere foi excluído do aparelho. Descarte este envio.',
      );
      return _Step.held;
    }
    final step = await _send(entry, request, resolved);
    if (step == _Step.sent && entry.kind == OutboxKinds.delete) {
      await dropDeleted(_db, entry.localId);
    }
    return step;
  }

  Future<bool> _isHidden(String localId) async {
    final row = await (_db.select(_db.localRecords)
          ..where((r) => r.localId.equals(localId)))
        .getSingleOrNull();
    return row?.deleted ?? false;
  }

  Future<_Step> _send(
    OutboxEntry entry,
    SyncRequest request,
    SyncRequest resolved, {
    int attempt = 0,
  }) async {
    final wasAmbiguous = entry.maybeCreated;
    try {
      // Marca antes de sair: se o app cair no meio, a criação conta como possivelmente gravada.
      if (entry.kind == OutboxKinds.create && !entry.maybeCreated) {
        await _setMaybeCreated(entry.seq, true);
      }
      final response = await _dio.request<dynamic>(
        resolved.path,
        data: await _bodyOf(resolved),
        options: Options(
          method: resolved.method,
          headers: {'If-Match': ?entry.baseEtag},
          receiveTimeout: switch (resolved.waitSeconds) {
            final seconds? => Duration(seconds: seconds),
            null => null,
          },
        ),
      );
      if (entry.kind == OutboxKinds.create && !_hasRecordId(response.data)) {
        await _hold(
          entry,
          OutboxStates.blocked,
          'O servidor respondeu sem confirmar o registro. Toque em tentar de novo; se repetir, avise o suporte.',
        );
        return _Step.held;
      }
      final done = await _confirm(entry, response);
      if (done) await _deleteSentFile(request);
      return _Step.sent;
    } on FileSystemException {
      await _hold(
        entry,
        OutboxStates.blocked,
        'O arquivo deste envio (foto ou laudo) não está mais no aparelho. Descarte este envio e tire a foto de novo.',
      );
      return _Step.held;
    } on DioException catch (e) {
      if (_neverLeft(e) && entry.kind == OutboxKinds.create) {
        await _setMaybeCreated(entry.seq, wasAmbiguous);
      }
      if (isNetworkError(e)) return _Step.offline;
      final status = e.response?.statusCode;
      if (status == 412 && attempt < _maxMergeRetries) {
        return _reconcile(entry, request, resolved, attempt);
      }
      // Excluir de novo o que já não existe é o resultado que a pessoa queria; vale
      // quando a resposta da primeira exclusão se perdeu.
      if (entry.kind == OutboxKinds.delete && (status == 404 || status == 410)) {
        await _confirmDelete(entry);
        return _Step.sent;
      }
      if (isPermanentRejection(status)) {
        // 409 de uma criação: a chave já é de outro registro, nada foi criado com ela.
        final spent = entry.kind == OutboxKinds.create && status == 409;
        await _hold(
          entry,
          OutboxStates.blocked,
          serverMessage(e),
          payloadJson: spent ? jsonEncode(request.withNewKey().toJson()) : null,
          // Recusa sem tentativa ambígua antes prova que nada foi criado. O mesmo vale
          // para 400 e 422: o corpo é o de antes, e o servidor confere a chave primeiro.
          maybeCreated: spent || !wasAmbiguous || status == 400 || status == 422 ? false : null,
        );
        return _Step.held;
      }
      if (entry.attempts + 1 >= _maxServerFailures) {
        await _hold(
          entry,
          OutboxStates.blocked,
          'O servidor não conseguiu receber este envio (${serverMessage(e)}). Toque em tentar de novo mais tarde; se repetir, avise o suporte.',
        );
        return _Step.held;
      }
      await _noteFailure(entry, serverMessage(e));
      return _Step.serverUnavailable;
    }
  }

  /// A conexão nem abriu: nada chegou ao servidor.
  static bool _neverLeft(DioException e) =>
      e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout;

  bool _hasRecordId(dynamic data) => data is Map<String, dynamic> && data['id'] is int;

  Future<void> _setMaybeCreated(int seq, bool value) async {
    await (_db.update(_db.outboxEntries)..where((e) => e.seq.equals(seq))).write(
      OutboxEntriesCompanion(maybeCreated: Value(value)),
    );
  }

  Future<void> _confirmDelete(OutboxEntry entry) async {
    await _db.transaction(() async {
      await (_db.delete(_db.outboxEntries)..where((e) => e.seq.equals(entry.seq))).go();
      await (_db.delete(_db.localRecords)..where((r) => r.localId.equals(entry.localId))).go();
    });
  }

  /// Outra pessoa mudou o registro: junta o que der; o resto vira conflito. Uma
  /// ação (finalizar, reagendar, mover) não leva o registro no corpo: nada a juntar,
  /// só o ETag novo e o reenvio.
  Future<_Step> _reconcile(
    OutboxEntry entry,
    SyncRequest request,
    SyncRequest resolved,
    int attempt,
  ) async {
    final Response<dynamic> current;
    try {
      current = await _readRecord(entry, resolved);
    } on DioException catch (e) {
      if (isNetworkError(e)) return _Step.offline;
      await _hold(entry, OutboxStates.blocked, serverMessage(e));
      return _Step.held;
    }
    final etag = current.headers.value('etag');
    if (_isAction(entry)) {
      final change = OutboxEntriesCompanion(baseEtag: Value(etag));
      await (_db.update(_db.outboxEntries)..where((e) => e.seq.equals(entry.seq))).write(change);
      return _send(entry.copyWithCompanion(change), request, resolved, attempt: attempt + 1);
    }
    final server = current.data as Map<String, dynamic>;
    final base = entry.baseJson == null
        ? const <String, dynamic>{}
        : jsonDecode(entry.baseJson!) as Map<String, dynamic>;
    final result = threeWayMerge(
      base: base,
      local: request.body ?? const {},
      server: server,
    );
    if (!result.clean) {
      await _hold(entry, OutboxStates.conflict, null, etag: etag, serverJson: jsonEncode(server));
      return _Step.held;
    }
    // A pessoa editou durante a leitura: a próxima rodada junta a versão nova.
    final latest = await (_db.select(_db.outboxEntries)..where((e) => e.seq.equals(entry.seq)))
        .getSingleOrNull();
    if (latest == null || latest.payloadJson != entry.payloadJson) return _Step.held;
    final merged = request.withBody(result.merged);
    final change = OutboxEntriesCompanion(
      baseEtag: Value(etag),
      baseJson: Value(jsonEncode(server)),
      payloadJson: Value(jsonEncode(merged.toJson())),
    );
    await (_db.update(_db.outboxEntries)..where((e) => e.seq.equals(entry.seq))).write(change);
    final again = await _resolve(merged);
    if (again == null) return _Step.held;
    return _send(entry.copyWithCompanion(change), merged, again, attempt: attempt + 1);
  }

  /// Pedido que age sobre o registro sem trazer os campos dele.
  static bool _isAction(OutboxEntry entry) =>
      entry.kind != OutboxKinds.update && entry.kind != OutboxKinds.delete;

  /// O registro como o servidor tem agora, pela leitura dele: o caminho do pedido
  /// pode ser de uma ação, que não aceita GET. Camada de solo só tem a lista da análise.
  Future<Response<dynamic>> _readRecord(OutboxEntry entry, SyncRequest resolved) async {
    final record = await (_db.select(_db.localRecords)
          ..where((r) => r.localId.equals(entry.localId)))
        .getSingleOrNull();
    final id = record?.serverId;
    if (record == null || id == null) return _dio.get<dynamic>(resolved.path);
    if (record.entity != 'soil-analysis-layers') {
      return _dio.get<dynamic>('${_readPath[record.entity] ?? '/${record.entity}'}/$id');
    }
    final data = jsonDecode(record.dataJson) as Map<String, dynamic>;
    final list = await _dio.get<dynamic>('/soil-analyses/${data['analysisId']}/layers');
    final layer = (list.data as List?)?.cast<Map<String, dynamic>>().where((l) => l['id'] == id).firstOrNull;
    if (layer == null) {
      throw DioException(
        requestOptions: list.requestOptions,
        response: Response<dynamic>(requestOptions: list.requestOptions, statusCode: 404),
      );
    }
    // A lista não traz ETag por item; sem ele não há como refazer o If-Match.
    return Response<dynamic>(requestOptions: list.requestOptions, data: layer, headers: list.headers);
  }

  /// Entidades cuja leitura por id não está em `/<entidade>/{id}`.
  static const _readPath = {'library': '/agricultural-libraries'};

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
    return request.withServerIds(known);
  }

  Future<Object?> _bodyOf(SyncRequest request) async {
    final file = request.filePath;
    if (file == null) return request.body;
    return FormData.fromMap({
      ...?request.body,
      'file': await MultipartFile.fromFile(file, filename: file.split('/').last),
    });
  }

  /// O servidor confirmou: guarda o id real e o dado oficial, e tira da fila. Se a
  /// pessoa editou o pedido enquanto ele estava no ar, o pedido fica com a edição
  /// (criação vira PUT para o registro criado) e o dado da tela não é sobrescrito.
  /// Devolve se o pedido saiu da fila.
  Future<bool> _confirm(OutboxEntry entry, Response<dynamic> response) {
    final data = response.data;
    final etag = response.headers.value('etag');
    return _db.transaction(() async {
      final current = await (_db.select(_db.outboxEntries)
            ..where((e) => e.seq.equals(entry.seq)))
          .getSingleOrNull();
      final edited = current != null && current.payloadJson != entry.payloadJson;
      if (!edited) {
        await (_db.delete(_db.outboxEntries)..where((e) => e.seq.equals(entry.seq))).go();
      }
      if (entry.kind == OutboxKinds.delete) {
        await (_db.delete(_db.localRecords)..where((r) => r.localId.equals(entry.localId))).go();
        return !edited;
      }
      // O que ainda espera deste registro parte do ETag novo, não do de quando nasceu.
      if (etag != null) {
        await (_db.update(_db.outboxEntries)
              ..where((e) => e.localId.equals(entry.localId) & e.seq.isBiggerThanValue(entry.seq)))
            .write(OutboxEntriesCompanion(baseEtag: Value(etag)));
      }
      // Nem toda resposta é o registro: gerar diagnóstico devolve um resumo. Só o
      // que traz o id do próprio registro pode substituir o dado guardado.
      final record = await (_db.select(_db.localRecords)
            ..where((r) => r.localId.equals(entry.localId)))
          .getSingleOrNull();
      final serverId = data is Map<String, dynamic> && data['id'] is int ? data['id'] as int : null;
      if (record == null || serverId == null) return !edited;
      if (record.serverId != null && record.serverId != serverId) return !edited;
      await _absorbDownloadedCopy(entry, serverId);
      await _pointChildrenAt(entry.localId, serverId);
      if (edited) {
        await (_db.update(_db.localRecords)..where((r) => r.localId.equals(entry.localId))).write(
          LocalRecordsCompanion(
            serverId: Value(serverId),
            etag: etag == null ? const Value.absent() : Value(etag),
          ),
        );
        await _rebase(current, entry, serverId, data, etag);
        return false;
      }
      // Com outro pedido do registro na fila, a tela mostra a edição da pessoa: a
      // resposta oficial chega quando o último pedido subir.
      final stillQueued = await (_db.select(_db.outboxEntries)
            ..where((e) => e.localId.equals(entry.localId))
            ..limit(1))
          .get();
      await (_db.update(_db.localRecords)..where((r) => r.localId.equals(entry.localId))).write(
        LocalRecordsCompanion(
          serverId: Value(serverId),
          dataJson: stillQueued.isEmpty ? Value(jsonEncode(data)) : const Value.absent(),
          etag: etag == null ? const Value.absent() : Value(etag),
          updatedAt: Value(_clock()),
        ),
      );
      return !edited;
    });
  }

  /// A edição que chegou durante o envio parte do que o servidor acabou de devolver.
  /// Uma criação editada vira PUT para o registro criado (sem a chave de criação).
  Future<void> _rebase(
    OutboxEntry current,
    OutboxEntry sent,
    int serverId,
    dynamic data,
    String? etag,
  ) async {
    var payload = current.payloadJson;
    var kind = current.kind;
    if (current.kind == OutboxKinds.create) {
      final request = SyncRequest.fromJson(jsonDecode(payload) as Map<String, dynamic>);
      final body = {...?request.body}..remove('clientRequestId');
      payload = jsonEncode(
        SyncRequest(
          method: 'PUT',
          path: _resourcePath(current.entity, request.path, serverId),
          body: body,
        ).toJson(),
      );
      kind = OutboxKinds.update;
    }
    await (_db.update(_db.outboxEntries)..where((e) => e.seq.equals(current.seq))).write(
      OutboxEntriesCompanion(
        kind: Value(kind),
        payloadJson: Value(payload),
        baseEtag: etag == null ? const Value.absent() : Value(etag),
        baseJson: Value(jsonEncode(data)),
        maybeCreated: const Value(false),
        attempts: const Value(0),
      ),
    );
  }

  /// Onde o registro criado é alterado. Visita nasce sob o talhão, mas mora em /visits.
  static String _resourcePath(String entity, String createPath, int id) => entity == 'visits'
      ? '/visits/$id'
      : '${createPath.split('?').first}/$id';

  Future<void> _deleteSentFile(SyncRequest request) async {
    final path = request.filePath;
    if (!request.deleteFileAfterSend || path == null) return;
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

  /// Filho que nasceu ligado ao id temporário do pai passa a apontar para o real;
  /// as telas agrupam pelo campo do JSON.
  Future<void> _pointChildrenAt(String parentLocalId, int serverId) async {
    final children = await (_db.select(_db.localRecords)
          ..where((r) => r.parentLocalId.equals(parentLocalId)))
        .get();
    for (final child in children) {
      final key = syncEntityOf(child.entity).parentKey;
      final data = jsonDecode(child.dataJson) as Map<String, dynamic>;
      if (key == null || data[key] == serverId) continue;
      data[key] = serverId;
      await (_db.update(_db.localRecords)..where((r) => r.localId.equals(child.localId))).write(
        LocalRecordsCompanion(dataJson: Value(jsonEncode(data))),
      );
    }
  }

  Future<void> _hold(
    OutboxEntry entry,
    String state,
    String? error, {
    String? etag,
    String? serverJson,
    String? payloadJson,
    bool? maybeCreated,
  }) async {
    await (_db.update(_db.outboxEntries)..where((e) => e.seq.equals(entry.seq))).write(
      OutboxEntriesCompanion(
        payloadJson: payloadJson == null ? const Value.absent() : Value(payloadJson),
        maybeCreated: maybeCreated == null ? const Value.absent() : Value(maybeCreated),
        state: Value(state),
        lastError: Value(error),
        attempts: Value(entry.attempts + 1),
        baseEtag: etag == null ? const Value.absent() : Value(etag),
        serverJson: serverJson == null ? const Value.absent() : Value(serverJson),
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

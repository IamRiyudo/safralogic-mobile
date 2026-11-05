import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../features/visit/pending_visit.dart';
import '../../db/app_database.dart';
import '../../storage/json_store.dart';
import '../sync_job.dart';
import 'record_store.dart';

/// Leva as filas antigas, em JSON, para a fila do banco, sem perder envio.
///
/// Tudo entra numa transação, e o id de cada pedido nasce do id antigo: se o app
/// cair no meio, repetir não duplica. Só depois do commit os arquivos saem do
/// caminho, com a cópia guardada em `.migrado`.
class JsonQueueMigration {
  JsonQueueMigration(this._db, this._store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final JsonStore _store;
  final DateTime Function() _clock;

  static const _visitsFile = 'fila_visitas';
  static const _jobsFile = 'fila_envios';

  Future<void> run() async {
    final visits = await _store.read(_visitsFile);
    final jobs = await _store.read(_jobsFile);
    if (visits == null && jobs == null) return;

    final visitList = (visits as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PendingVisit.fromJson)
        .toList();
    final jobList = (jobs as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(SyncJob.fromJson)
        .toList();

    await _db.transaction(() async {
      for (final visit in visitList) {
        await _importVisit(visit);
      }
      for (final job in jobList) {
        await _importJob(job);
      }
    });

    await _retire(_visitsFile, visits);
    await _retire(_jobsFile, jobs);
  }

  Future<void> _retire(String file, Object? content) async {
    if (content == null) return;
    await _store.write('$file.migrado', content);
    await _store.delete(file);
  }

  Future<void> _importVisit(PendingVisit visit) async {
    final recordId = _uuidFrom(visit.localId);
    await _ensureRecord(
      localId: recordId,
      entity: 'visits',
      serverId: visit.serverId,
      day: visit.date,
      data: {
        'title': visit.title,
        'date': visit.dateParam,
        'fieldId': visit.fieldId,
        ...visit.toCreateRequest(),
      },
    );
    if (!visit.created) {
      await _op(
        opId: 'visit-${visit.localId}',
        entity: 'visits',
        localId: recordId,
        kind: OutboxKinds.create,
        request: SyncRequest(
          method: 'POST',
          path: '/fields/${visit.fieldId}/visits',
          body: visit.toCreateRequest(),
        ),
        blocked: visit.blocked || visit.idConflict,
        lastError: visit.lastError,
      );
    }
    for (var i = visit.uploadedPhotos; i < visit.photos.length; i++) {
      await _op(
        opId: 'visit-${visit.localId}-photo-$i',
        entity: 'visits',
        localId: recordId,
        kind: OutboxKinds.photo,
        request: SyncRequest(
          method: 'POST',
          path: '/visits/${localRef(recordId)}/photos',
          body: {'clientPhotoId': _uuidFrom('${visit.localId}-$i')},
          filePath: visit.photos[i],
          deleteFileAfterSend: true,
        ),
      );
    }
  }

  Future<void> _importJob(SyncJob job) async {
    final recordId = _uuidFrom(job.localId);
    final isCreate = job.kind == SyncKinds.createOperation;
    final entity = isCreate ? 'operations' : 'visits';
    await _ensureRecord(
      localId: recordId,
      entity: entity,
      serverId: job.targetId,
      data: job.requestBody ?? const {},
    );
    await _op(
      opId: 'job-${job.localId}',
      entity: entity,
      localId: recordId,
      kind: isCreate ? OutboxKinds.create : job.kind,
      request: SyncRequest(method: job.method, path: job.path, body: job.requestBody),
      blocked: job.blocked,
      lastError: job.lastError,
    );
  }

  Future<void> _ensureRecord({
    required String localId,
    required String entity,
    required Map<String, dynamic> data,
    int? serverId,
    DateTime? day,
  }) async {
    // As telas leem o id de dentro do JSON; o que não subiu ganha o id temporário.
    final tempId = serverId == null ? newTempId() : null;
    await _db.into(_db.localRecords).insert(
      LocalRecordsCompanion.insert(
        localId: localId,
        entity: entity,
        serverId: Value(serverId),
        tempId: Value(tempId),
        day: Value(day),
        dataJson: jsonEncode({...data, 'id': serverId ?? tempId}),
        updatedAt: _clock(),
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<void> _op({
    required String opId,
    required String entity,
    required String localId,
    required String kind,
    required SyncRequest request,
    bool blocked = false,
    String? lastError,
  }) async {
    await _db.into(_db.outboxEntries).insert(
      OutboxEntriesCompanion.insert(
        opId: opId,
        entity: entity,
        localId: localId,
        kind: kind,
        payloadJson: jsonEncode(request.toJson()),
        state: Value(blocked ? OutboxStates.blocked : OutboxStates.pending),
        lastError: Value(lastError),
        createdAt: _clock(),
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  /// O id antigo não tem o formato de UUID que as referências exigem. Derivar
  /// em vez de sortear mantém a migração repetível.
  static String _uuidFrom(String seed) {
    var hash = 0xcbf29ce484222325.toUnsigned(64);
    final digits = StringBuffer();
    for (var round = 0; digits.length < 32; round++) {
      for (final unit in '$round:$seed'.codeUnits) {
        hash = ((hash ^ unit) * 0x100000001b3).toUnsigned(64);
      }
      digits.write(hash.toRadixString(16).padLeft(16, '0'));
    }
    final hex = digits.toString();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-4${hex.substring(13, 16)}-'
        'a${hex.substring(17, 20)}-${hex.substring(20, 32)}';
  }
}

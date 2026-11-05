import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/app_database.dart';
import 'engine/record_store.dart';
import 'engine/three_way_merge.dart';

/// Um campo que a pessoa e o servidor mudaram, cada um para um valor.
class FieldConflict {
  const FieldConflict(this.field, this.mine, this.server);

  final String field;
  final Object? mine;
  final Object? server;
}

/// O que a tela "Conflito" mostra: a edição da pessoa e o registro como está no
/// servidor, só nos campos em que os dois lados discordam.
class ConflictData {
  const ConflictData({
    required this.seq,
    required this.mine,
    required this.server,
    required this.base,
  });

  /// Pedido da fila que está em conflito.
  final int seq;
  final Map<String, dynamic> mine;
  final Map<String, dynamic> server;
  final Map<String, dynamic> base;

  /// Devolve nada quando o pedido não está em conflito ou não guardou o servidor.
  static ConflictData? fromEntry(OutboxEntry entry) {
    final serverJson = entry.serverJson;
    if (entry.state != OutboxStates.conflict || serverJson == null) return null;
    final request = SyncRequest.fromJson(
      jsonDecode(entry.payloadJson) as Map<String, dynamic>,
    );
    return ConflictData(
      seq: entry.seq,
      mine: request.body ?? const {},
      server: jsonDecode(serverJson) as Map<String, dynamic>,
      base: entry.baseJson == null
          ? const {}
          : jsonDecode(entry.baseJson!) as Map<String, dynamic>,
    );
  }

  List<FieldConflict> get fields {
    final result = threeWayMerge(base: base, local: mine, server: server);
    return [
      for (final field in mine.keys)
        if (result.conflicts.contains(field))
          FieldConflict(field, mine[field], server[field]),
    ];
  }
}

/// Resolve um conflito depois que a pessoa viu os dois lados: ou reenvia a edição
/// dela (todos os campos, ou parte deles com o valor do servidor), ou fica com o
/// servidor. Nada se resolve sozinho.
class ConflictResolver {
  ConflictResolver(this._database, {this.onResolved});

  final Future<AppDatabase> Function() _database;

  /// Chamado depois que um pedido volta para a fila, para o motor enviar.
  final void Function()? onResolved;

  /// "Manter a minha": reenvia com o ETag novo que o motor guardou ao parar.
  /// [useServerFor] são os campos em que a pessoa preferiu o valor do servidor; o
  /// resto vai como ela editou. O que só o servidor mudou também fica como está lá.
  Future<void> keepMine(int seq, {Set<String> useServerFor = const {}}) async {
    final db = await _database();
    final resolved = await db.transaction(() async {
      final entry = await _conflicted(db, seq);
      final data = entry == null ? null : ConflictData.fromEntry(entry);
      if (entry == null || data == null) return false;
      final merged = {
        ...threeWayMerge(base: data.base, local: data.mine, server: data.server).merged,
        for (final field in useServerFor)
          if (data.mine.containsKey(field)) field: data.server[field],
      };
      final request = SyncRequest.fromJson(
        jsonDecode(entry.payloadJson) as Map<String, dynamic>,
      ).withBody(merged);
      await (db.update(db.outboxEntries)..where((e) => e.seq.equals(seq))).write(
        OutboxEntriesCompanion(
          payloadJson: Value(jsonEncode(request.toJson())),
          baseJson: Value(entry.serverJson),
          serverJson: const Value(null),
          state: const Value(OutboxStates.pending),
          attempts: const Value(0),
          lastError: const Value(null),
        ),
      );
      await _showOnRecord(db, entry.localId, merged);
      return true;
    });
    if (resolved) onResolved?.call();
  }

  /// "Usar a do servidor": a alteração da pessoa sai da fila e o registro passa a
  /// ser o do servidor, com o ETag dele.
  Future<void> useServer(int seq) async {
    final db = await _database();
    await db.transaction(() async {
      final entry = await _conflicted(db, seq);
      final serverJson = entry?.serverJson;
      if (entry == null || serverJson == null) return;
      await (db.update(db.localRecords)..where((r) => r.localId.equals(entry.localId))).write(
        LocalRecordsCompanion(
          dataJson: Value(serverJson),
          etag: entry.baseEtag == null ? const Value.absent() : Value(entry.baseEtag),
        ),
      );
      await (db.delete(db.outboxEntries)..where((e) => e.seq.equals(seq))).go();
    });
  }

  Future<OutboxEntry?> _conflicted(AppDatabase db, int seq) async {
    final entry = await (db.select(db.outboxEntries)..where((e) => e.seq.equals(seq))).getSingleOrNull();
    return entry != null && entry.state == OutboxStates.conflict ? entry : null;
  }

  /// A tela do registro mostra o que vai ser enviado.
  Future<void> _showOnRecord(AppDatabase db, String localId, Map<String, dynamic> sent) async {
    final record = await (db.select(db.localRecords)..where((r) => r.localId.equals(localId))).getSingleOrNull();
    if (record == null) return;
    final data = jsonDecode(record.dataJson) as Map<String, dynamic>;
    await (db.update(db.localRecords)..where((r) => r.localId.equals(localId))).write(
      LocalRecordsCompanion(dataJson: Value(jsonEncode({...data, ...sent}))),
    );
  }
}

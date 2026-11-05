import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../storage/json_store.dart';
import 'engine/json_migration.dart';

/// Leva as filas antigas (`fila_visitas` e `fila_envios`, em JSON) para o banco da
/// conta, uma vez, antes da primeira rodada do motor.
///
/// Depois da migração, completa o que as telas precisam e a migração não grava:
/// o `id` dentro do JSON de cada registro. Sem ele, a agenda não consegue ler a
/// visita ou a operação que estava na fila. Registro que ainda não subiu ganha um
/// id temporário negativo, como os criados agora; o que já subiu usa o do servidor.
/// Repetir é seguro: só toca no registro que ainda está sem `id`.
class LegacyQueueImport {
  LegacyQueueImport(this._db, this._store);

  final AppDatabase _db;
  final JsonStore _store;

  Future<void> run() async {
    await JsonQueueMigration(_db, _store).run();
    await _completeIds();
  }

  Future<void> _completeIds() async {
    final rows = await (_db.select(
      _db.localRecords,
    )..where((r) => r.dataJson.like('%"id":%').not())).get();
    for (final row in rows) {
      final data = jsonDecode(row.dataJson);
      if (data is! Map<String, dynamic> || data.containsKey('id')) continue;
      final tempId = row.serverId == null ? (row.tempId ?? _newTempId()) : null;
      await (_db.update(
        _db.localRecords,
      )..where((r) => r.localId.equals(row.localId))).write(
        LocalRecordsCompanion(
          dataJson: Value(jsonEncode({...data, 'id': row.serverId ?? tempId})),
          tempId: tempId == null ? const Value.absent() : Value(tempId),
        ),
      );
    }
  }

  /// Negativo para nunca cruzar com id do servidor, e dentro dos 53 bits do JSON
  /// (a mesma regra dos registros criados pelas telas).
  static int _newTempId() {
    final random = Random.secure();
    return -(1 + random.nextInt(1 << 31) * (1 << 20) + random.nextInt(1 << 20));
  }
}

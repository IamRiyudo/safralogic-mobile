import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/conflict_resolver.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';

void main() {
  late AppDatabase db;
  late ConflictResolver resolver;
  var syncs = 0;

  setUp(() {
    syncs = 0;
    db = AppDatabase(
      DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
    );
    resolver = ConflictResolver(() async => db, onResolved: () => syncs++);
  });
  tearDown(() => db.close());

  /// Registro baixado com `date`, `area` e `operator`; a pessoa mudou data e área,
  /// o servidor mudou a data e o operador.
  Future<int> conflicted() async {
    await db.into(db.localRecords).insert(
      LocalRecordsCompanion.insert(
        localId: 'r1',
        entity: 'operations',
        serverId: const Value(7),
        dataJson: jsonEncode({'id': 7, 'date': '2026-11-04', 'area': 12, 'operator': 'Ana'}),
        etag: const Value('"v1"'),
        updatedAt: DateTime(2026, 11, 1),
      ),
    );
    return db.into(db.outboxEntries).insert(
      OutboxEntriesCompanion.insert(
        opId: 'op1',
        entity: 'operations',
        localId: 'r1',
        kind: OutboxKinds.update,
        payloadJson: jsonEncode(
          const SyncRequest(
            method: 'PUT',
            path: '/operations/7',
            body: {'date': '2026-11-04', 'area': 12, 'operator': 'Ana'},
          ).toJson(),
        ),
        baseJson: Value(jsonEncode({'id': 7, 'date': '2026-11-03', 'area': 10, 'operator': 'Ana'})),
        baseEtag: const Value('"v2"'),
        state: const Value(OutboxStates.conflict),
        attempts: const Value(1),
        serverJson: Value(jsonEncode({'id': 7, 'date': '2026-11-06', 'area': 10, 'operator': 'Rui'})),
        createdAt: DateTime(2026, 11, 4, 9, 30),
      ),
    );
  }

  Future<OutboxEntry> entry(int seq) =>
      (db.select(db.outboxEntries)..where((e) => e.seq.equals(seq))).getSingle();

  test('ConflictData lista só o campo mudado dos dois lados', () async {
    final seq = await conflicted();
    final data = ConflictData.fromEntry(await entry(seq))!;

    expect(data.fields.map((f) => f.field), ['date']);
    expect(data.fields.single.mine, '2026-11-04');
    expect(data.fields.single.server, '2026-11-06');
  });

  test('manter a minha reenvia com o ETag novo, o servidor base e o que ele mudou', () async {
    final seq = await conflicted();

    await resolver.keepMine(seq);

    final e = await entry(seq);
    expect(e.state, OutboxStates.pending);
    expect(e.attempts, 0);
    expect(e.serverJson, isNull);
    expect(e.baseEtag, '"v2"');
    expect(jsonDecode(e.baseJson!)['date'], '2026-11-06');
    // minha data, minha área, e o operador que o servidor mudou (não se desfaz).
    expect(jsonDecode(e.payloadJson)['body'], {'date': '2026-11-04', 'area': 12, 'operator': 'Rui'});
    expect(syncs, 1);
  });

  test('escolha por campo: o campo do servidor entra no envio e no registro', () async {
    final seq = await conflicted();

    await resolver.keepMine(seq, useServerFor: {'date'});

    final e = await entry(seq);
    expect(jsonDecode(e.payloadJson)['body']['date'], '2026-11-06');
    final record = await (db.select(db.localRecords)..where((r) => r.localId.equals('r1'))).getSingle();
    expect(jsonDecode(record.dataJson)['date'], '2026-11-06');
    expect(jsonDecode(record.dataJson)['area'], 12);
  });

  test('usar a do servidor tira o pedido e deixa o registro como o servidor tem', () async {
    final seq = await conflicted();

    await resolver.useServer(seq);

    expect(await db.select(db.outboxEntries).get(), isEmpty);
    final record = await (db.select(db.localRecords)..where((r) => r.localId.equals('r1'))).getSingle();
    expect(jsonDecode(record.dataJson), {'id': 7, 'date': '2026-11-06', 'area': 10, 'operator': 'Rui'});
    expect(record.etag, '"v2"');
    expect(syncs, 0);
  });

  test('pedido que não está em conflito não é mexido', () async {
    final seq = await conflicted();
    await (db.update(db.outboxEntries)..where((e) => e.seq.equals(seq)))
        .write(const OutboxEntriesCompanion(state: Value(OutboxStates.pending)));

    await resolver.keepMine(seq);
    await resolver.useServer(seq);

    expect(await db.select(db.outboxEntries).get(), hasLength(1));
    expect(syncs, 0);
  });
}

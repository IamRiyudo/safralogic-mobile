import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/local_data.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';
import 'package:safralogic_mobile/core/sync/pending_sends.dart';
import 'package:safralogic_mobile/features/agenda/sync_job_tile.dart';
import 'package:safralogic_mobile/features/producers/producers_repository.dart';

/// Cadeia criada sem sinal cujo primeiro envio o servidor recusou: o caso que o
/// teste no emulador mostrou, com o CPF de um produtor que já existia.
void main() {
  late AppDatabase db;
  late LocalData local;
  late PendingSends pending;

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
    );
    local = LocalData(database: () async => db, onWrite: () {});
    pending = PendingSends(database: () async => db);
    await pending.start();
    addTearDown(() async {
      pending.dispose();
      await db.close();
    });
  });

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

  Future<Map<String, dynamic>> producer() => local.create(
    'producers',
    data: {'name': 'Produtor novo', 'documentType': 'CPF', 'farmCount': 0},
    request: const SyncRequest(
      method: 'POST',
      path: '/producers',
      body: {'name': 'Produtor novo', 'cpf': '529.982.247-25', 'clientRequestId': 'chave-1'},
    ),
  );

  /// A fazenda sobe depois do produtor: o pedido dela aponta para ele.
  Future<Map<String, dynamic>> farm(int producerId) async => local.create(
    'farms',
    parentId: producerId,
    data: {'name': 'Fazenda nova'},
    request: SyncRequest(
      method: 'POST',
      path: '/farms',
      body: {'name': 'Fazenda nova', 'producerId': await local.refOf('producers', producerId)},
    ),
  );

  Future<void> reject(String entity) async {
    await (db.update(db.outboxEntries)..where((e) => e.entity.equals(entity))).write(
      const OutboxEntriesCompanion(
        state: Value(OutboxStates.blocked),
        lastError: Value('Já existe um produtor com este CPF/CNPJ.'),
        attempts: Value(1),
      ),
    );
  }

  Future<OutboxEntry> entryOf(String entity) =>
      (db.select(db.outboxEntries)..where((e) => e.entity.equals(entity))).getSingle();

  test('o que espera atrás de um envio parado aparece na lista', () async {
    final p = await producer();
    await farm(p['id'] as int);
    await reject('producers');
    await settle();

    expect(pending.items.map((i) => i.entity), ['producers', 'farms']);
  });

  test('dependentes contam os netos, não só os filhos diretos', () async {
    final p = await producer();
    final f = await farm(p['id'] as int);
    await local.create(
      'fields',
      parentId: f['id'] as int,
      data: {'identification': 'Talhão novo'},
      request: SyncRequest(
        method: 'POST',
        path: '/fields',
        body: {'farmId': await local.refOf('farms', f['id'] as int)},
      ),
    );
    await reject('producers');
    await settle();

    final root = pending.items.firstWhere((i) => i.entity == 'producers');
    expect(pending.dependentsOf(root).map((i) => i.entity), ['farms', 'fields']);
  });

  test('descartar a criação leva junto o que dependia dela', () async {
    final p = await producer();
    await farm(p['id'] as int);
    await reject('producers');
    await settle();

    await pending.discard(pending.items.firstWhere((i) => i.entity == 'producers'));
    await settle();

    expect(await db.select(db.outboxEntries).get(), isEmpty);
    expect(await db.select(db.localRecords).get(), isEmpty);
  });

  test('descartar devolve ao que era um registro do servidor que apontava para o descartado', () async {
    final p = await producer();
    await db.into(db.localRecords).insert(
      LocalRecordsCompanion.insert(
        localId: newLocalId(),
        entity: 'farms',
        serverId: const Value(5),
        dataJson: jsonEncode({'id': 5, 'name': 'Fazenda antiga', 'producerId': 1}),
        updatedAt: DateTime(2026, 11, 5),
      ),
    );
    await local.update(
      'farms',
      5,
      data: {'id': 5, 'name': 'Fazenda antiga', 'producerId': p['id']},
      request: SyncRequest(
        method: 'PUT',
        path: '/farms/5',
        body: {'producerId': await local.refOf('producers', p['id'] as int)},
      ),
    );
    await reject('producers');
    await settle();

    await pending.discard(pending.items.firstWhere((i) => i.entity == 'producers'));
    await settle();

    expect(await db.select(db.outboxEntries).get(), isEmpty);
    final kept = await local.byId('farms', 5);
    expect(kept?['producerId'], 1);
  });

  test('o aviso de descartar diz o que se perde junto', () async {
    final p = await producer();
    final f = await farm(p['id'] as int);
    await farm(p['id'] as int);
    await local.create(
      'fields',
      parentId: f['id'] as int,
      data: {'identification': 'Talhão novo'},
      request: SyncRequest(
        method: 'POST',
        path: '/fields',
        body: {'farmId': await local.refOf('farms', f['id'] as int)},
      ),
    );
    await reject('producers');
    await settle();

    final root = pending.items.firstWhere((i) => i.entity == 'producers');
    expect(
      SyncJobTile.discardMessage(root, dependents: pending.dependentsOf(root)),
      'Este cadastro não será enviado e sairá do celular, junto com o que depende dele: 2 fazendas e 1 talhão.',
    );
  });

  test('editar uma criação parada corrige o próprio pedido e volta a tentar', () async {
    final p = await producer();
    final f = await farm(p['id'] as int);
    await reject('producers');

    await ProducersRepository(local).save(
      id: p['id'] as int,
      name: 'Produtor novo',
      email: 'novo@example.com',
      document: '41832607950',
    );

    final entries = await db.select(db.outboxEntries).get();
    expect(entries.map((e) => e.entity), ['producers', 'farms'], reason: 'sem PUT preso atrás do POST');
    final entry = await entryOf('producers');
    expect(entry.state, OutboxStates.pending);
    expect(entry.lastError, isNull);
    final body = SyncRequest.fromJson(jsonDecode(entry.payloadJson) as Map<String, dynamic>).body!;
    expect(body['cpf'], '418.326.079-50');
    expect(body['clientRequestId'], 'chave-1', reason: 'só 409 de chave gasta troca a chave');
    expect(f['id'], isNegative);
  });

  test('trocar CPF por CNPJ não deixa os dois no pedido', () async {
    final p = await producer();
    await reject('producers');

    await ProducersRepository(local).save(
      id: p['id'] as int,
      name: 'Produtor novo',
      email: 'novo@example.com',
      document: '11222333000181',
    );

    final entry = await entryOf('producers');
    final body = SyncRequest.fromJson(jsonDecode(entry.payloadJson) as Map<String, dynamic>).body!;
    expect(body['cnpj'], '11.222.333/0001-81');
    expect(body['cpf'], isNull);
    expect((await local.byId('producers', p['id'] as int))?['documentType'], 'CNPJ');
  });

  test('o documento que espera envio volta para o formulário; o que já subiu, não', () async {
    final p = await producer();
    final repository = ProducersRepository(local);

    expect(await repository.unsentDocument(p['id'] as int), '529.982.247-25');

    await (db.update(db.localRecords)).write(const LocalRecordsCompanion(serverId: Value(9)));
    await db.delete(db.outboxEntries).go();
    expect(await repository.unsentDocument(9), isNull);
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/local_data.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_engine.dart';

import '../support/fake_backend.dart';

void main() {
  late AppDatabase db;
  late LocalData local;
  late int writes;

  setUp(() {
    db = AppDatabase(
      DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
    );
    writes = 0;
    local = LocalData(database: () async => db, onWrite: () => writes++);
  });

  tearDown(() => db.close());

  SyncRequest post(String path, Map<String, dynamic> body) =>
      SyncRequest(method: 'POST', path: path, body: body);

  Future<void> downloaded(String entity, int id, Map<String, dynamic> data, {String? parent}) =>
      db.into(db.localRecords).insert(
        LocalRecordsCompanion.insert(
          localId: newLocalId(),
          entity: entity,
          serverId: Value(id),
          parentLocalId: Value(parent),
          sortKey: Value('${data['name'] ?? ''}'.toLowerCase()),
          searchText: Value('${data['name'] ?? ''}'.toLowerCase()),
          dataJson: jsonEncode({'id': id, ...data}),
          updatedAt: DateTime(2026),
        ),
      );

  test('criar sem sinal devolve id negativo, aparece na lista e avisa o motor', () async {
    final saved = await local.create(
      'farms',
      data: {'name': 'Boa Vista'},
      request: post('/farms', {'name': 'Boa Vista'}),
    );

    expect(saved['id'] as int, isNegative);
    expect(writes, 1);
    expect((await local.all('farms')).single['name'], 'Boa Vista');
    expect((await local.byId('farms', saved['id'] as int))?['name'], 'Boa Vista');
  });

  test('o filho referencia o pai ainda não enviado, e o envio usa o id real', () async {
    final farm = await local.create(
      'farms',
      data: {'name': 'Boa Vista'},
      request: post('/farms', {'name': 'Boa Vista'}),
    );
    final farmId = farm['id'] as int;
    final field = await local.create(
      'fields',
      parentId: farmId,
      data: {'farmId': farmId, 'identification': 'Talhão 1'},
      request: post('/fields', {'farmId': await local.refOf('farms', farmId)}),
    );
    final backend = FakeBackend(
      (r) => FakeReply(201, r.path == '/farms' ? {'id': 40, 'name': 'Boa Vista'} : {'id': 90, 'farmId': 40}),
    );
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = backend;

    await SyncEngine(db: db, dio: dio).upload();

    expect(backend.last.body['farmId'], 40);
    expect((await local.byId('farms', farmId))?['id'], 40, reason: 'tela aberta com o id antigo');
    expect((await local.byId('farms', 40))?['name'], 'Boa Vista');
    expect((await local.byId('fields', field['id'] as int))?['farmId'], 40);
    expect(await local.all('fields', parentId: 40), hasLength(1));
  });

  test('enquanto o pai não sobe, o filho já aponta para o pai no campo do JSON', () async {
    final farm = await local.create('farms', data: {'name': 'A'}, request: post('/farms', {}));
    final farmId = farm['id'] as int;
    final field = await local.create(
      'fields',
      parentId: farmId,
      data: {'farmId': farmId, 'identification': 'T'},
      request: post('/fields', {'farmId': await local.refOf('farms', farmId)}),
    );
    final other = await local.create('farms', data: {'name': 'B'}, request: post('/farms', {}));
    final backend = FakeBackend((r) => FakeReply(201, {'id': r.body['name'] == null ? 1 : 2}));
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = backend;

    await SyncEngine(db: db, dio: dio).upload();

    expect(other['id'], isNot(farmId));
    expect((await local.byId('fields', field['id'] as int))?['farmId'], 1);
  });

  test('filtra pelo pai, e pai desconhecido devolve vazio em vez de tudo', () async {
    await downloaded('producers', 1, {'name': 'Ana'});
    final ana = await (db.select(db.localRecords)..where((r) => r.serverId.equals(1))).getSingle();
    await downloaded('farms', 10, {'name': 'De Ana'}, parent: ana.localId);
    await downloaded('farms', 11, {'name': 'De outro'});

    expect((await local.all('farms', parentId: 1)).single['name'], 'De Ana');
    expect(await local.all('farms', parentId: 999), isEmpty);
    expect(await local.all('farms'), hasLength(2));
  });

  test('pagina com total certo e último sinalizado', () async {
    for (var i = 1; i <= 25; i++) {
      await downloaded('producers', i, {'name': 'P${i.toString().padLeft(2, '0')}'});
    }

    final first = await local.page('producers', page: 0, size: 20);
    final second = await local.page('producers', page: 1, size: 20);

    expect(first.items.first['name'], 'P01');
    expect(first.items, hasLength(20));
    expect(first.totalElements, 25);
    expect(first.isLast, isFalse);
    expect(second.items, hasLength(5));
    expect(second.isLast, isTrue);
  });

  test('busca ignora acento e caixa', () async {
    await local.create('producers', data: {'name': 'José Conceição'}, request: post('/producers', {}));
    await local.create('producers', data: {'name': 'Bia'}, request: post('/producers', {}));

    final found = await local.page('producers', page: 0, search: 'CONCEICAO');

    expect(found.items.single['name'], 'José Conceição');
    expect(found.totalElements, 1);
  });

  test('excluir some da lista na hora, antes de o servidor confirmar', () async {
    await downloaded('farms', 7, {'name': 'Boa Vista'});

    await local.delete(
      'farms',
      7,
      request: const SyncRequest(method: 'DELETE', path: '/farms/7'),
    );

    expect(await local.all('farms'), isEmpty);
    expect(await local.byId('farms', 7), isNull);
    expect(await db.select(db.outboxEntries).get(), hasLength(1));
  });

  group('exclusão em cascata', () {
    Future<LocalRecord> row(int id) =>
        (db.select(db.localRecords)..where((r) => r.serverId.equals(id))).getSingle();

    Future<void> tree() async {
      await downloaded('farms', 1, {'name': 'Fazenda'});
      await downloaded('fields', 2, {'identification': 'T'}, parent: (await row(1)).localId);
      await downloaded('cycles', 3, {'name': 'Safra'}, parent: (await row(2)).localId);
    }

    const remove = SyncRequest(method: 'DELETE', path: '/farms/1');

    test('tudo abaixo some na hora, com um pedido só, da raiz', () async {
      await tree();

      await local.deleteTree('farms', 1, request: remove);

      expect(await local.all('farms'), isEmpty);
      expect(await local.all('fields'), isEmpty);
      expect(await local.all('cycles'), isEmpty);
      final entries = await db.select(db.outboxEntries).get();
      expect(jsonDecode(entries.single.payloadJson)['path'], '/farms/1');
    });

    test('filho que nunca subiu fica escondido, com a fila guardada, até o servidor confirmar', () async {
      await tree();
      final field = await local.byId('fields', 2);
      await local.create(
        'operations',
        parentId: 2,
        data: {'fieldId': field!['id']},
        request: post('/operations', {'fieldId': 2}),
      );

      await local.deleteTree('farms', 1, request: remove);

      final entries = await db.select(db.outboxEntries).get();
      expect(entries, hasLength(2));
      expect(await local.all('operations'), isEmpty);
    });

    test('edição pendente de um filho fica guardada, sem subir, enquanto a exclusão espera', () async {
      await tree();
      await local.update(
        'fields',
        2,
        data: {'id': 2, 'identification': 'Novo'},
        request: const SyncRequest(method: 'PUT', path: '/fields/2', body: {'identification': 'Novo'}),
      );

      await local.deleteTree('farms', 1, request: remove);

      final kinds = (await db.select(db.outboxEntries).get()).map((e) => e.kind);
      expect(kinds, [OutboxKinds.update, OutboxKinds.delete]);
    });

    test('raiz que nunca subiu não chama o servidor', () async {
      final farm = await local.create('farms', data: {'name': 'A'}, request: post('/farms', {}));
      final id = farm['id'] as int;
      await local.create(
        'fields',
        parentId: id,
        data: {'farmId': id},
        request: post('/fields', {'farmId': await local.refOf('farms', id)}),
      );

      await local.deleteTree('farms', id, request: remove);

      expect(await db.select(db.outboxEntries).get(), isEmpty);
      expect(await db.select(db.localRecords).get(), isEmpty);
    });

    test('irmão de fora da árvore fica', () async {
      await tree();
      await downloaded('farms', 9, {'name': 'Outra'});

      await local.deleteTree('farms', 1, request: remove);

      expect((await local.all('farms')).single['name'], 'Outra');
    });
  });

  test('registrar sem o registro no aparelho avisa em vez de gravar errado', () async {
    await expectLater(
      local.update(
        'farms',
        999,
        data: const {},
        request: const SyncRequest(method: 'PUT', path: '/farms/999'),
      ),
      throwsStateError,
    );
  });

  test('avisa a tela quando o banco muda', () async {
    final changed = Completer<void>();
    final subscription = local.changes.listen((_) {
      if (!changed.isCompleted) changed.complete();
    });
    addTearDown(subscription.cancel);
    await Future<void>.delayed(Duration.zero);

    await local.create('farms', data: {'name': 'A'}, request: post('/farms', {}));

    await changed.future.timeout(const Duration(seconds: 2));
  });
}

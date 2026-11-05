import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/features/library/library_repository.dart';
import 'package:safralogic_mobile/features/library/library_types.dart';

import 'support/biblioteca_support.dart';
import 'support/fake_backend.dart';
import 'support/local_support.dart';

Map<String, dynamic> _item(int id, String name, String type) => {'id': id, 'name': name, 'type': type};

Map<String, dynamic> _payload(OutboxEntry e) => jsonDecode(e.payloadJson) as Map<String, dynamic>;

void main() {
  // Dois bancos em memória no mesmo teste, de propósito (com e sem sinal).
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late TestLocal local;
  late LibraryRepository repo;

  setUp(() {
    local = TestLocal();
    repo = LibraryRepository(local: local.data);
  });
  tearDown(() => local.close());

  test('lista por nome, sem acento nem caixa, 20 por página', () async {
    for (var i = 1; i <= 45; i++) {
      await seedIndexed(local, 'library', _item(i, 'Item ${i.toString().padLeft(2, '0')}', 'PEST'));
    }
    await seedIndexed(local, 'library', _item(100, 'Deficiência de Magnésio', 'DEFICIENCY'));

    final first = await repo.listPage(0);
    expect(first.items, hasLength(20));
    expect(first.totalElements, 46);
    expect(first.isLast, isFalse);
    expect(first.items.first.name, 'Deficiência de Magnésio'); // "d" vem antes de "i"

    final last = await repo.listPage(2);
    expect(last.items, hasLength(6));
    expect(last.isLast, isTrue);

    final found = await repo.listPage(0, name: ' DEFICIENCIA ');
    expect(found.items.map((i) => i.id), [100]);
    expect(found.totalElements, 1);
  });

  test('filtro de tipo soma com a busca e pagina', () async {
    for (var i = 1; i <= 25; i++) {
      await seedIndexed(local, 'library', _item(i, 'Praga $i', 'PEST'));
    }
    await seedIndexed(local, 'library', _item(50, 'Ferrugem asiática', 'DISEASE'));
    await seedIndexed(local, 'library', _item(51, 'Praga que é doença', 'DISEASE'));

    final pests = await repo.listPage(1, type: LibraryType.pest);
    expect(pests.totalElements, 25);
    expect(pests.items, hasLength(5));
    expect(pests.isLast, isTrue);

    final diseases = await repo.listPage(0, type: LibraryType.disease, name: 'praga');
    expect(diseases.items.map((i) => i.id), [51]);
  });

  test('criar sem sinal aparece na hora com id negativo e entra na fila com a chave', () async {
    final created = await repo.create(
      name: '  Mosca-branca ',
      type: LibraryType.pest,
      clientRequestId: 'chave-1',
    );

    expect(created.id, isNegative);
    expect(created.name, 'Mosca-branca');
    final page = await repo.listPage(0, name: 'mosca');
    expect(page.items.single.id, created.id);

    final entry = (await local.outbox()).single;
    final request = _payload(entry);
    expect(request['method'], 'POST');
    expect(request['path'], '/agricultural-libraries');
    expect(request['body'], {'name': 'Mosca-branca', 'type': 'PEST', 'clientRequestId': 'chave-1'});
  });

  test('editar item que desceu do servidor manda PUT no id real', () async {
    await seedIndexed(local, 'library', _item(5, 'Lagarta', 'PEST'));

    final saved = await repo.update(5, name: ' Lagarta-do-cartucho ', type: LibraryType.pest);

    expect(saved.name, 'Lagarta-do-cartucho');
    expect((await repo.listPage(0)).items.single.name, 'Lagarta-do-cartucho');
    final request = _payload((await local.outbox()).single);
    expect(request['method'], 'PUT');
    expect(request['path'], '/agricultural-libraries/5');
    expect(request['body'], {'name': 'Lagarta-do-cartucho', 'type': 'PEST'});
  });

  test('editar item criado sem sinal mexe no que ainda não subiu, sem segundo pedido de criação', () async {
    final created = await repo.create(name: 'Mosca', type: LibraryType.pest, clientRequestId: 'k');

    await repo.update(created.id, name: 'Mosca-branca', type: LibraryType.disease);

    final item = (await repo.listPage(0)).items.single;
    expect(item.name, 'Mosca-branca');
    expect(item.type, 'DISEASE');
    final entries = await local.outbox();
    expect(entries.where((e) => _payload(e)['method'] == 'POST'), hasLength(1));
  });

  test('excluir tira da lista e pede DELETE no id real', () async {
    await seedIndexed(local, 'library', _item(5, 'Lagarta', 'PEST'));
    await seedIndexed(local, 'library', _item(6, 'Ferrugem', 'DISEASE'));

    await repo.delete(5);

    expect((await repo.listPage(0)).items.map((i) => i.id), [6]);
    final request = _payload((await local.outbox()).single);
    expect(request['method'], 'DELETE');
    expect(request['path'], '/agricultural-libraries/5');
  });

  test('excluir item que nunca subiu cancela o pedido de criação', () async {
    final created = await repo.create(name: 'Mosca', type: LibraryType.pest, clientRequestId: 'k');

    await repo.delete(created.id);

    expect((await repo.listPage(0)).items, isEmpty);
    expect(await local.outbox(), isEmpty);
  });

  test('com sinal, a criação sobe pelo motor e o item guarda o id do servidor', () async {
    final backend = FakeBackend((r) => FakeReply(201, _item(77, 'Mosca-branca', 'PEST')));
    final dio = Dio(BaseOptions(baseUrl: 'http://fake.test'))..httpClientAdapter = backend;
    final online = TestLocal(dio: dio);
    addTearDown(online.close);
    final onlineRepo = LibraryRepository(local: online.data);

    final created = await onlineRepo.create(name: 'Mosca-branca', type: LibraryType.pest, clientRequestId: 'k');
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(backend.requests.single.path, '/agricultural-libraries');
    expect(backend.requests.single.body, {'name': 'Mosca-branca', 'type': 'PEST', 'clientRequestId': 'k'});
    expect(await online.outbox(), isEmpty);
    // A tela que ainda segura o id negativo continua achando o item.
    expect(await online.data.byId('library', created.id), isNotNull);
    expect(await online.data.byId('library', 77), isNotNull);
  });

  test('recusa do servidor fica parada na fila, com o motivo, e o item segue no aparelho', () async {
    final backend = FakeBackend((r) => FakeReply(409, {'message': 'Já existe um item com esse nome.'}));
    final dio = Dio(BaseOptions(baseUrl: 'http://fake.test'))..httpClientAdapter = backend;
    final online = TestLocal(dio: dio);
    addTearDown(online.close);

    await LibraryRepository(local: online.data)
        .create(name: 'Lagarta', type: LibraryType.pest, clientRequestId: 'k');
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final entry = (await online.outbox()).single;
    expect(entry.state, OutboxStates.blocked);
    expect(entry.lastError, 'Já existe um item com esse nome.');
    expect((await LibraryRepository(local: online.data).listPage(0)).items, hasLength(1));
  });
}

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_engine.dart';

import 'support/fake_backend.dart';
import 'support/local_support.dart';
import 'support/register_local.dart';

/// A cadeia produtor, fazenda, talhão e safra criada inteira sem sinal e enviada
/// depois, pelo motor real, contra o backend falso.
void main() {
  late TestLocal local;
  late Repos repos;
  late FakeBackend backend;
  late SyncEngine engine;

  setUp(() {
    local = TestLocal();
    repos = Repos(local);
    backend = FakeBackend((r) => FakeReply(404));
    engine = SyncEngine(
      db: local.db,
      dio: Dio(BaseOptions(baseUrl: 'http://teste'))..httpClientAdapter = backend,
    );
  });
  tearDown(() => local.close());

  /// Cria a cadeia inteira no aparelho. Devolve os ids negativos das telas.
  Future<({int producer, int farm, int field, int cycle})> createChain() async {
    final producer = await repos.producers.save(
      name: 'Carla Dias',
      email: 'carla@mail.com',
      document: '52998224725',
    );
    final farm = await repos.farms.save(name: 'Boa Vista', city: 'Rio Verde', state: 'GO', producerId: producer.id);
    final field = await repos.fields.save(
      farmId: farm.id,
      identification: 'Talhão 1',
      area: 40,
      soilType: 'Argiloso',
      crop: 'Soja',
    );
    final cycle = await repos.cycles.start(field.id);
    return (producer: producer.id, farm: farm.id, field: field.id, cycle: cycle.id);
  }

  FakeReply serverChain(RecordedRequest r) {
    final body = r.body as Map<String, dynamic>? ?? {};
    switch ('${r.method} ${r.path}') {
      case 'POST /producers':
        return FakeReply(201, {'id': 100, 'name': body['name'], 'email': body['email'], 'documentType': 'CPF', 'farmCount': 0});
      case 'POST /farms':
        return FakeReply(201, {'id': 200, 'name': body['name'], 'city': 'Rio Verde', 'state': 'GO', 'producerId': body['producerId'], 'fieldCount': 0});
      case 'POST /fields':
        return FakeReply(201, {'id': 300, 'farmId': body['farmId'], 'identification': body['identification'], 'area': 40, 'currentCrop': 'Soja', 'soilType': 'Argiloso'});
      case 'POST /fields/300/cycles':
        return FakeReply(201, {'id': 400, 'fieldId': 300, 'name': 'Safra Soja 2026/27', 'culture': 'Soja', 'startDate': '2026-11-05', 'status': 'ACTIVE'});
    }
    return FakeReply(404);
  }

  test('a cadeia criada sem sinal sobe na ordem, cada filho com o id real do pai', () async {
    final ids = await createChain();
    expect([ids.producer, ids.farm, ids.field, ids.cycle], everyElement(isNegative));
    expect(await local.data.all('farms', parentId: ids.producer), hasLength(1), reason: 'tudo já aparece no aparelho');
    expect(await local.data.all('cycles', parentId: ids.field), hasLength(1));

    backend.handler = serverChain;
    expect(await engine.upload(), isNotNull);

    expect(backend.requests.map((r) => '${r.method} ${r.path}'), [
      'POST /producers',
      'POST /farms',
      'POST /fields',
      'POST /fields/300/cycles',
    ]);
    expect((backend.requests[1].body as Map)['producerId'], 100);
    expect((backend.requests[2].body as Map)['farmId'], 200);
    expect((backend.requests[3].body as Map)['startedOn'], isNotNull);
    for (final r in backend.requests) {
      expect((r.body as Map)['clientRequestId'], matches(RegExp(r'^[0-9a-f-]{36}$')));
    }
    expect(await local.outbox(), isEmpty);

    // Tela aberta com o id negativo continua achando o registro depois de confirmado.
    final farm = (await local.data.byId('farms', ids.farm))!;
    expect(farm['id'], 200);
    expect(farm['producerId'], 100);
    expect((await local.data.byId('fields', ids.field))!['farmId'], 200);
    expect((await local.data.byId('cycles', ids.cycle))!['fieldId'], 300);
  });

  test('editar e localizar uma fazenda que ainda não subiu: o cadastro sobe uma vez e a localização depois', () async {
    final producer = await repos.producers.save(name: 'Carla Dias', email: 'c@mail.com', document: '52998224725');
    final farm = await repos.farms.save(name: 'Boa Vista', city: 'Rio Verde', state: 'GO', producerId: producer.id);
    await repos.farms.save(id: farm.id, name: 'Boa Vista Nova', city: 'Rio Verde', state: 'GO');
    await repos.farms.saveLocation(farm.id, latitude: -17.8, longitude: -50.9);
    await repos.producers.save(id: producer.id, name: 'Carla D. Dias', email: 'c@mail.com');

    backend.handler = (r) {
      final body = r.body as Map<String, dynamic>? ?? {};
      return switch ('${r.method} ${r.path}') {
        'POST /producers' => FakeReply(201, {'id': 100, 'name': body['name'], 'email': 'c@mail.com', 'documentType': 'CPF'}),
        'POST /farms' => FakeReply(201, {'id': 200, 'name': body['name'], 'city': 'Rio Verde', 'state': 'GO', 'producerId': 100}),
        'PATCH /farms/200/location' => FakeReply(200, {'id': 200, 'name': 'Boa Vista Nova', 'city': 'Rio Verde', 'state': 'GO', 'producerId': 100, 'latitude': -17.8, 'longitude': -50.9}),
        _ => FakeReply(404),
      };
    };
    await engine.upload();

    expect(backend.requests.map((r) => '${r.method} ${r.path}'), [
      'POST /producers',
      'POST /farms',
      'PATCH /farms/200/location',
    ]);
    expect((backend.requests[0].body as Map)['name'], 'Carla D. Dias', reason: 'a edição foi para o próprio cadastro');
    expect((backend.requests[1].body as Map)['name'], 'Boa Vista Nova');
    expect(backend.requests[2].body, {'latitude': -17.8, 'longitude': -50.9});
    final saved = (await local.data.byId('farms', farm.id))!;
    expect(saved['latitude'], -17.8);
  });

  test('CPF repetido na carteira: a recusa chega no envio e o pedido fica parado, com o motivo', () async {
    final ids = await createChain();
    backend.handler = (r) => r.path == '/producers'
        ? FakeReply(409, {'messages': ['Já existe um produtor com este documento.']})
        : serverChain(r);
    await engine.upload();

    final queue = await local.outbox();
    final producerEntry = queue.firstWhere((e) => e.entity == 'producers');
    expect(producerEntry.state, OutboxStates.blocked);
    expect(producerEntry.lastError, 'Já existe um produtor com este documento.');
    expect(backend.requests.map((r) => r.path), ['/producers'], reason: 'os filhos esperam o pai');
    expect(await local.data.byId('producers', ids.producer), isNotNull, reason: 'segue na lista do aparelho');
    expect(producerEntry.payloadJson, contains('529.982.247-25'), reason: 'o CPF só está no pedido da fila');
  });

  test('safra recusada porque já existe outra ativa fica parada com o motivo', () async {
    await seedRow(local, 'producers', producerJson(1, 'Ana Souza'));
    await seedRow(local, 'farms', farmJson(1, 'Boa Vista'), parentEntity: 'producers', parentId: 1);
    await seedRow(local, 'fields', fieldJson(3), parentEntity: 'farms', parentId: 1);
    await repos.cycles.start(3);

    backend.handler = (r) => FakeReply(409, {'messages': ['Já existe ciclo ativo para o talhão.']});
    await engine.upload();

    final entry = (await local.outbox()).single;
    expect(entry.state, OutboxStates.blocked);
    expect(entry.lastError, 'Já existe ciclo ativo para o talhão.');
    expect(pathOf(entry), '/fields/3/cycles');
  });

  test('excluir produtor criado sem sinal tira tudo do aparelho e da fila, sem chamar o servidor', () async {
    final ids = await createChain();
    await repos.producers.delete(ids.producer);

    expect(await local.outbox(), isEmpty);
    for (final entity in ['producers', 'farms', 'fields']) {
      expect(await local.data.all(entity), isEmpty, reason: entity);
    }
    expect(backend.requests, isEmpty);
  });

  test('excluir produtor já enviado some com fazendas e talhões e enfileira a exclusão de cada um', () async {
    await seedRow(local, 'producers', producerJson(1, 'Ana Souza'));
    await seedRow(local, 'farms', farmJson(5, 'Boa Vista'), parentEntity: 'producers', parentId: 1);
    await seedRow(local, 'farms', farmJson(6, 'Santa Maria'), parentEntity: 'producers', parentId: 1);
    await seedRow(local, 'fields', fieldJson(7, farmId: 5), parentEntity: 'farms', parentId: 5);
    await seedRow(local, 'producers', producerJson(2, 'Bruno Lima'));
    await seedRow(local, 'farms', farmJson(8, 'Outra'), parentEntity: 'producers', parentId: 2);

    await repos.producers.delete(1);

    expect(await local.data.all('farms'), hasLength(1), reason: 'a fazenda de outro produtor fica');
    expect(await local.data.all('fields'), isEmpty);
    expect(await local.data.all('producers'), hasLength(1));
    final queue = await local.outbox();
    expect(queue.map((e) => '${methodOf(e)} ${pathOf(e)}'), [
      'DELETE /fields/7',
      'DELETE /farms/5',
      'DELETE /farms/6',
      'DELETE /producers/1',
    ]);
  });

  test('a busca e as páginas leem do banco e acham o produtor criado sem sinal', () async {
    await repos.producers.save(name: 'Conceição Dias', email: 'c@mail.com', document: '52998224725');
    final page = await repos.producers.loader(query: 'conceicao')(0);
    expect(page.items.single.name, 'Conceição Dias');
    expect(page.totalElements, 1);
    expect(page.items.single.id, isNegative);
  });
}

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/storage/json_store.dart';
import 'package:safralogic_mobile/core/sync/sync_job.dart';
import 'package:safralogic_mobile/core/sync/sync_queue.dart';

import 'support/sync_support.dart';

void main() {
  late Directory dir;
  late ScriptedAdapter server;
  late Dio dio;
  late int sent;

  SyncQueue newQueue() => SyncQueue(
    dio: dio,
    store: JsonStore(() async => dir),
    onSent: () async => sent++,
  );

  Future<SyncJob> enqueueOperation(SyncQueue q, {String key = 'chave-1'}) =>
      q.enqueue(
        kind: SyncKinds.createOperation,
        method: 'POST',
        path: '/operations',
        title: 'Plantio',
        subtitle: 'Talhão 7, 20/11/2026 às 07:30',
        body: {'fieldId': 7, 'type': 'PLANTING', 'area': 10.0},
        clientRequestId: key,
      );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('fila_envios_');
    server = ScriptedAdapter();
    dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = server;
    sent = 0;
  });

  tearDown(() => dir.delete(recursive: true));

  test('sem sinal o pedido fica na fila e nada é perdido', () async {
    final q = newQueue();
    await enqueueOperation(q);
    server.dropConnection();
    await q.sync();

    expect(q.items, hasLength(1));
    expect(q.items.single.blocked, isFalse);
    expect(q.offline, isTrue);
    expect(sent, 0);
  });

  test('o reenvio usa a mesma chave e o 201 limpa a fila', () async {
    final q = newQueue();
    await enqueueOperation(q, key: 'chave-do-formulario');
    server
      ..dropConnection()
      ..reply(201, {'id': 1});
    await q.sync();
    await q.sync();

    expect(server.calls, hasLength(2));
    for (final c in server.calls) {
      expect(c.method, 'POST');
      expect(c.path, '/operations');
      expect((c.data as Map)['clientRequestId'], 'chave-do-formulario');
      expect((c.data as Map)['fieldId'], 7);
    }
    expect(q.isEmpty, isTrue);
    expect(q.offline, isFalse);
    expect(sent, 1);
  });

  test('200 do reenvio (operação já criada) também limpa a fila', () async {
    final q = newQueue();
    await enqueueOperation(q);
    server.reply(200, {'id': 1});
    await q.sync();

    expect(q.isEmpty, isTrue);
    expect(sent, 1);
  });

  test('sobrevive a reabrir o app, com a mesma chave', () async {
    final first = newQueue();
    await enqueueOperation(first, key: 'chave-persistida');
    first.dispose();

    final reopened = newQueue();
    server.dropConnection();
    await reopened.start(); // lê o arquivo e tenta enviar: sem sinal
    addTearDown(reopened.dispose);

    expect(reopened.items, hasLength(1));
    expect(reopened.items.single.clientRequestId, 'chave-persistida');
    expect(reopened.items.single.title, 'Plantio');
    expect(reopened.items.single.subtitle, 'Talhão 7, 20/11/2026 às 07:30');

    server.reply(201, {'id': 1});
    await reopened.sync();
    expect((server.calls.last.data as Map)['clientRequestId'], 'chave-persistida');
    expect(reopened.isEmpty, isTrue);
  });

  test('409 para o envio com o motivo escrito e o retry troca a chave', () async {
    final q = newQueue();
    final job = await enqueueOperation(q, key: 'chave-velha');
    server.reply(409, {'messages': ['Identificador de envio já utilizado']});
    await q.sync();

    expect(q.items.single.blocked, isTrue);
    expect(q.items.single.lastError, contains('conflito'));
    await q.sync(); // parado: não chama o servidor de novo
    expect(server.calls, hasLength(1));

    server.reply(201, {'id': 2});
    await q.retry(job.localId);
    final newKey = (server.calls.last.data as Map)['clientRequestId'];
    expect(newKey, isNot('chave-velha'));
    expect(newKey, matches(RegExp(r'^[0-9a-f-]{36}$')));
    expect(q.isEmpty, isTrue);
  });

  test('422 (sem safra ativa) para com a mensagem do servidor e o retry mantém a chave', () async {
    final q = newQueue();
    final job = await enqueueOperation(q, key: 'chave-422');
    server.reply(422, {'messages': ['Nenhuma safra ativa neste talhão']});
    await q.sync();

    expect(q.items.single.blocked, isTrue);
    expect(q.items.single.lastError, 'Nenhuma safra ativa neste talhão');

    server.reply(201, {'id': 3});
    await q.retry(job.localId);
    expect((server.calls.last.data as Map)['clientRequestId'], 'chave-422');
    expect(q.isEmpty, isTrue);
  });

  test('401, 408, 429 e 5xx continuam tentando', () async {
    final q = newQueue();
    await enqueueOperation(q);
    for (final status in [401, 408, 429, 500, 503]) {
      server.reply(status, {'message': 'tente depois'});
      await q.sync();
      expect(q.items.single.blocked, isFalse, reason: 'status $status');
    }
    server.reply(201, {'id': 4});
    await q.sync();
    expect(q.isEmpty, isTrue);
    expect(server.calls, hasLength(6));
  });

  test('outros 4xx definitivos (404) param o envio', () async {
    final q = newQueue();
    await enqueueOperation(q);
    server.reply(404, {'messages': ['Talhão não encontrado']});
    await q.sync();
    expect(q.items.single.blocked, isTrue);
    expect(q.items.single.lastError, 'Talhão não encontrado');
  });

  test('finalizar visita: PUT sem corpo, sem chave, e pedido repetido não duplica', () async {
    final q = newQueue();
    final a = await q.enqueue(
      kind: SyncKinds.finalizeVisit,
      method: 'PUT',
      path: '/visits/12/finalize',
      title: 'Finalizar visita',
      targetId: 12,
    );
    final b = await q.enqueue(
      kind: SyncKinds.finalizeVisit,
      method: 'PUT',
      path: '/visits/12/finalize',
      title: 'Finalizar visita',
      targetId: 12,
    );
    expect(b.localId, a.localId);
    expect(q.items, hasLength(1));
    expect(q.pendingFor(SyncKinds.finalizeVisit, 12), isNotNull);
    expect(q.pendingFor(SyncKinds.finalizeVisit, 13), isNull);

    server.reply(200, {'id': 12, 'open': false});
    await q.sync();
    expect(server.calls.single.method, 'PUT');
    expect(server.calls.single.path, '/visits/12/finalize');
    expect(server.calls.single.data, isNull);
    expect(q.isEmpty, isTrue);
  });

  test('clear apaga a fila e o arquivo', () async {
    final q = newQueue();
    await enqueueOperation(q);
    await q.clear();
    expect(q.isEmpty, isTrue);

    final reopened = newQueue();
    await reopened.start();
    addTearDown(reopened.dispose);
    expect(reopened.isEmpty, isTrue);
  });
}

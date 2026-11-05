import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/storage/json_store.dart';
import 'package:safralogic_mobile/features/visit/pending_visit.dart';
import 'package:safralogic_mobile/features/visit/visit_queue.dart';

/// Servidor de mentira: cada chamada tira a próxima resposta da fila do roteiro.
class _ScriptedAdapter implements HttpClientAdapter {
  final List<Object> script = [];
  final List<RequestOptions> calls = [];

  void reply(int status, [Object? body]) =>
      script.add((status, body ?? <String, dynamic>{}));
  void dropConnection() => script.add('drop');

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    calls.add(options);
    final next = script.removeAt(0);
    if (next == 'drop') {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    final (status, data) = next as (int, Object);
    return ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory dir;
  late _ScriptedAdapter server;
  late Dio dio;

  VisitQueue newQueue() => VisitQueue(
    dio: dio,
    store: JsonStore(() async => dir),
    baseDir: () async => dir,
  );

  /// `add` já dispara um envio por conta própria; espera ele acabar.
  Future<String> addVisit(
    VisitQueue q, {
    List<String> photos = const [],
  }) async {
    final id = await q.add(
      fieldId: 3,
      title: 'Monitoramento',
      date: DateTime(2026, 11, 5),
      photoPaths: photos,
    );
    do {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    } while (q.syncing);
    return id;
  }

  List<RequestOptions> posts() =>
      server.calls.where((c) => c.method == 'POST').toList();

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('fila_visitas_');
    server = _ScriptedAdapter();
    dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = server;
  });

  tearDown(() => dir.delete(recursive: true));

  test(
    'o reenvio depois de queda de sinal usa o mesmo clientRequestId',
    () async {
      final q = newQueue();
      server.dropConnection();
      await addVisit(q);
      server.reply(200, {'id': 9});
      await q.sync();

      final ids = posts()
          .map((c) => (c.data as Map)['clientRequestId'])
          .toList();
      expect(ids, hasLength(2));
      expect(
        ids[0],
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(ids[1], ids[0]);
      expect(q.isEmpty, isTrue);
    },
  );

  test('o clientRequestId sobrevive a reabrir a fila', () async {
    final q = newQueue();
    server.dropConnection();
    await addVisit(q);
    final before = q.items.single.clientRequestId;
    q.dispose();

    final reopened = newQueue();
    server.dropConnection();
    await reopened.start();
    reopened.dispose();

    expect(reopened.items.single.clientRequestId, before);
    expect((posts().last.data as Map)['clientRequestId'], before);
  });

  test('visita antiga sem id ganha um e o mantém depois de reabrir', () async {
    await JsonStore(() async => dir).write('fila_visitas', [
      {
        'localId': 'a',
        'fieldId': 3,
        'title': 'Antiga',
        'date': '2026-11-01',
        'createdAt': '2026-11-01T08:00:00.000',
        'photos': <String>[],
        'diagnosticItems': <Map<String, dynamic>>[],
      },
    ]);
    server.dropConnection();
    final q = newQueue();
    await q.start();
    final id = q.items.single.clientRequestId;
    q.dispose();

    server.dropConnection();
    final again = newQueue();
    await again.start();
    again.dispose();

    expect(id, isNotEmpty);
    expect(again.items.single.clientRequestId, id);
  });

  test('visita antiga com criação já tentada confere o servidor uma vez antes de criar', () async {
    await JsonStore(() async => dir).write('fila_visitas', [
      {
        'localId': 'a',
        'fieldId': 3,
        'title': 'Antiga',
        'date': '2026-11-01',
        'createdAt': '2026-11-01T08:00:00.000',
        'createAttempted': true,
        'photos': <String>[],
      },
    ]);
    server.reply(200, {
      'content': [
        {'id': 77, 'title': 'Antiga', 'date': '2026-11-01'},
      ],
    });
    final q = newQueue();
    await q.start();
    q.dispose();

    expect(posts(), isEmpty);
    expect(q.isEmpty, isTrue);
  });

  test('200 (visita já criada) e 201 limpam a fila', () async {
    final q = newQueue();
    server.reply(200, {'id': 1});
    await addVisit(q);
    await q.sync();
    expect(q.isEmpty, isTrue);

    server.reply(201, {'id': 2});
    await addVisit(q);
    await q.sync();
    expect(q.isEmpty, isTrue);
  });

  test('409 não repete o envio e deixa a visita parada, com aviso', () async {
    final q = newQueue();
    server.reply(409, {
      'messages': ['visit.client-request-id-conflict'],
    });
    await addVisit(q);
    await q.sync();
    await q.sync();

    final v = q.items.single;
    expect(posts(), hasLength(1));
    expect(v.blocked, isTrue);
    expect(v.lastError, contains('já foi usado'));
    expect(v.statusLabel, 'Envio parado');
  });

  test('tentar de novo depois do 409 usa uma chave nova', () async {
    final q = newQueue();
    server.reply(409, {});
    await addVisit(q);
    await q.sync();
    final old = q.items.single.clientRequestId;

    server.reply(201, {'id': 5});
    await q.retry(q.items.single.localId);

    expect((posts().last.data as Map)['clientRequestId'], isNot(old));
    expect(q.isEmpty, isTrue);
  });

  test(
    '413 na foto mostra a mensagem do servidor e não reenvia em laço',
    () async {
      final photo = File('${dir.path}/foto.jpg')..writeAsBytesSync([1, 2, 3]);
      final q = newQueue();
      server
        ..reply(201, {'id': 4}) // cria
        ..reply(200, {'fotos': []}) // confere fotos
        ..reply(413, {
          'messages': ['A foto passa de 10 MB.'],
        });
      await addVisit(q, photos: [photo.path]);
      await q.sync();
      await q.sync();
      await q.sync();

      final v = q.items.single;
      expect(server.calls, hasLength(3));
      expect(v.lastError, 'A foto passa de 10 MB.');
      expect(v.blocked, isTrue);
    },
  );

  test(
    'sem sinal continua tentando depois; erro de servidor 5xx também',
    () async {
      final q = newQueue();
      server.reply(503, {});
      await addVisit(q);
      await q.sync();
      expect(q.items.single.blocked, isFalse);
      server.reply(201, {'id': 1});
      await q.sync();
      expect(q.isEmpty, isTrue);
    },
  );

  test('o estado parado sobrevive a reabrir o app', () {
    final v = PendingVisit(
      localId: 'x',
      fieldId: 1,
      title: 't',
      date: DateTime(2026, 11, 5),
      createdAt: DateTime(2026, 11, 5),
    )..blocked = true;
    expect(PendingVisit.fromJson(v.toJson()).blocked, isTrue);
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' show FormData;
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_engine.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';

import 'support/fake_backend.dart';
import 'support/visit_support.dart';

Map<String, dynamic> _visitJson({
  int id = 55,
  List<String> fotos = const [],
  String status = 'OPEN',
}) => {
  'id': id,
  'fieldId': 3,
  'title': 'Vistoria',
  'date': '2026-11-05',
  'status': status,
  'fotos': fotos,
  'diagnosticItems': <Object>[],
};

FakeReply _happy(RecordedRequest r) {
  if (r.method == 'POST' && r.path.endsWith('/visits')) {
    return FakeReply(201, _visitJson());
  }
  if (r.method == 'POST' && r.path.endsWith('/photos')) {
    return FakeReply(200, _visitJson(fotos: ['fotos/x.jpg']));
  }
  if (r.method == 'PUT' && r.path.endsWith('/finalize')) {
    return FakeReply(200, _visitJson(status: 'FINALIZED'));
  }
  if (r.method == 'PUT') return FakeReply(200, _visitJson());
  if (r.method == 'DELETE') return FakeReply(204);
  return FakeReply(404);
}

void main() {
  late VisitStack stack;
  late Directory source;

  setUp(() async {
    stack = VisitStack(handler: _happy);
    addTearDown(() async {
      stack.pending.dispose();
      stack.agenda.dispose();
      await stack.local.close();
      await stack.dir?.delete(recursive: true);
    });
    source = await Directory.systemTemp.createTemp('seletor_');
    addTearDown(() => source.delete(recursive: true));
    await stack.accountDir();
    await stack.local.seed('fields', {
      'id': 3,
      'farmId': 1,
      'identification': 'Talhão 3',
    });
    await stack.local.seed(
      'cycles',
      {
        'id': 4,
        'fieldId': 3,
        'status': 'FINISHED',
        'startDate': '2026-01-01',
        'endDate': '2026-08-31',
      },
      parentEntity: 'fields',
      parentId: 3,
    );
    await stack.local.seed(
      'cycles',
      {'id': 5, 'fieldId': 3, 'status': 'ACTIVE', 'startDate': '2026-09-01'},
      parentEntity: 'fields',
      parentId: 3,
    );
    await stack.local.seed('library', {
      'id': 12,
      'name': 'Ferrugem',
      'type': 'DISEASE',
    });
  });

  File photo(String name) =>
      File('${source.path}/$name')..writeAsBytesSync([1, 2, 3, 4]);

  Future<Map<String, dynamic>> payload(OutboxEntry e) async =>
      jsonDecode(e.payloadJson) as Map<String, dynamic>;

  Future<Visit> create({
    List<String> photos = const [],
    DateTime? date,
    List<DiagnosticItem> items = const [],
  }) {
    return stack
        .repository(clock: () => DateTime.utc(2026, 11, 3, 11, 15))
        .create(
          fieldId: 3,
          title: 'Vistoria',
          date: date ?? DateTime(2026, 11, 3),
          clientRequestId: 'chave-1',
          diagnostico: 'Lagarta no V4',
          items: items,
          photoPaths: photos,
        );
  }

  test('sem sinal: a visita nasce no banco com id negativo, hora do campo, safra ativa e a chave', () async {
    await create();

    final visits = await stack.local.data.all('visits');
    final visit = Visit.fromJson(visits.single);
    expect(visit.id, isNegative);
    expect(visit.title, 'Vistoria');
    expect(visit.open, isTrue);

    final entry = (await stack.local.outbox()).single;
    final request = await payload(entry);
    expect(entry.kind, OutboxKinds.create);
    expect(request['path'], '/fields/3/visits');
    expect(request['body'], {
      'clientRequestId': 'chave-1',
      'title': 'Vistoria',
      'date': '2026-11-03',
      'diagnostico': 'Lagarta no V4',
      'cycleId': 5,
      'startedAt': '2026-11-03T11:15:00.000Z',
    });
  });

  test(
    'a data cai numa safra já encerrada: leva o id dela, não o da ativa',
    () async {
      await create(date: DateTime(2026, 6, 10));

      final body =
          (await payload((await stack.local.outbox()).single))['body'] as Map;
      expect(body['cycleId'], 4);
    },
  );

  test('data fora de qualquer safra do aparelho: sem cycleId, vale a ativa do servidor', () async {
    await create(date: DateTime(2025, 12, 1));

    final body =
        (await payload((await stack.local.outbox()).single))['body'] as Map;
    expect(body.containsKey('cycleId'), isFalse);
  });

  test('item diagnóstico leva o id da biblioteca; item criado sem sinal vira referência', () async {
    final created = await stack.local.data.create(
      'library',
      data: {'name': 'Lagarta', 'type': 'PEST'},
      request: const SyncRequest(
        method: 'POST',
        path: '/agri-library',
        body: {'name': 'Lagarta'},
      ),
    );
    await create(
      items: [
        const DiagnosticItem(
          name: 'Ferrugem',
          nivel: 'SEVERO',
          libraryItemId: 12,
        ),
        DiagnosticItem(
          name: 'Lagarta',
          nivel: 'LEVE',
          libraryItemId: created['id'] as int,
        ),
      ],
    );

    final entries = await stack.local.outbox();
    final items =
        ((await payload(entries.last))['body'] as Map)['diagnosticItems']
            as List;
    expect(items[0], {
      'name': 'Ferrugem',
      'nivel': 'SEVERO',
      'libraryItemId': 12,
    });
    expect(
      (items[1] as Map)['libraryItemId'],
      matches(r'^@local:[0-9a-f-]{36}$'),
    );
  });

  test('foto: copiada para a pasta da conta, pedido próprio com clientPhotoId e arquivo apagado ao subir', () async {
    final original = photo('a.jpg');
    await create(photos: [original.path]);

    final entries = await stack.local.outbox();
    expect(entries.map((e) => e.kind), [OutboxKinds.create, OutboxKinds.photo]);
    final request = await payload(entries.last);
    final copy = File(request['filePath'] as String);
    expect(copy.path, startsWith('${stack.dir!.path}/visitas/'));
    expect(copy.existsSync(), isTrue);
    expect(original.existsSync(), isTrue);
    expect(request['deleteFileAfterSend'], isTrue);
    expect(
      (request['body'] as Map)['clientPhotoId'],
      matches(r'^[0-9a-f-]{36}$'),
    );
    expect(request['path'], matches(r'^/visits/@local:[0-9a-f-]{36}/photos$'));

    expect(await stack.upload(), UploadOutcome.finished);

    expect(stack.backend.requests.map((r) => '${r.method} ${r.path}'), [
      'POST /fields/3/visits',
      'POST /visits/55/photos',
    ]);
    expect(copy.existsSync(), isFalse);
    expect(await stack.local.outbox(), isEmpty);
    final form = stack.backend.requests.last.body as FormData;
    expect(form.fields.map((f) => f.key), ['clientPhotoId']);
    expect(form.files.single.key, 'file');
  });

  test(
    'o id negativo continua achando a visita depois que o servidor confirma',
    () async {
      final id = (await create()).id;

      await stack.upload();

      final byOld = await stack.local.data.byId('visits', id);
      expect(byOld?['id'], 55);
      expect(Visit.fromJson(byOld!).id, 55);
    },
  );

  test('recusa do servidor fica na fila com o motivo, e a visita continua na lista', () async {
    stack.backend.handler = (_) => FakeReply(422, {
      'messages': ['Talhão sem ciclo ativo'],
    });
    await create();

    await stack.upload();

    final entry = (await stack.local.outbox()).single;
    expect(entry.state, OutboxStates.blocked);
    expect(entry.lastError, 'Talhão sem ciclo ativo');
    expect(await stack.local.data.all('visits'), hasLength(1));
  });

  test('finalizar leva a hora do campo e muda a visita na hora; sobe depois da criação, com o id real', () async {
    final id = (await create()).id;

    await stack
        .repository(clock: () => DateTime.utc(2026, 11, 3, 14, 30))
        .finalize(id);

    expect(
      Visit.fromJson((await stack.local.data.byId('visits', id))!).open,
      isFalse,
    );
    final entries = await stack.local.outbox();
    expect(entries.map((e) => e.kind), [OutboxKinds.create, 'finalize']);
    expect((await payload(entries.last))['body'], {
      'finishedAt': '2026-11-03T14:30:00.000Z',
    });

    await stack.upload();
    expect(stack.backend.requests.map((r) => '${r.method} ${r.path}'), [
      'POST /fields/3/visits',
      'PUT /visits/55/finalize',
    ]);
  });

  test(
    'editar visita que ainda não subiu muda o próprio pedido de criação',
    () async {
      final id = (await create()).id;

      await stack.repository().update(
        id,
        title: 'Vistoria revisada',
        diagnostico: 'D',
        atividades: 'A',
        proximasEtapas: 'P',
        items: const [],
        keptPhotoKeys: const [],
      );

      final entry = (await stack.local.outbox()).single;
      final body = (await payload(entry))['body'] as Map;
      expect(entry.kind, OutboxKinds.create);
      expect(body['title'], 'Vistoria revisada');
      expect(body['clientRequestId'], 'chave-1');
      expect(body['proximasEtapas'], 'P');
    },
  );

  test('editar visita enviada: PUT sem fotos se nada foi tirado, fotos novas depois do PUT', () async {
    await stack.local.seed(
      'visits',
      _visitJson(id: 90, fotos: ['fotos/a.jpg', 'fotos/b.jpg']),
      parentEntity: 'fields',
      parentId: 3,
    );
    final original = photo('n.jpg');

    await stack.repository().update(
      90,
      title: 'Novo título',
      diagnostico: 'D',
      atividades: 'A',
      proximasEtapas: 'P',
      items: const [
        DiagnosticItem(name: 'Ferrugem', nivel: 'LEVE', libraryItemId: 12),
      ],
      keptPhotoKeys: const ['fotos/a.jpg', 'fotos/b.jpg'],
      newPhotoPaths: [original.path],
    );

    final entries = await stack.local.outbox();
    expect(entries.map((e) => e.kind), [OutboxKinds.update, OutboxKinds.photo]);
    final put = await payload(entries.first);
    expect(put['method'], 'PUT');
    expect(put['path'], '/visits/90');
    expect((put['body'] as Map).containsKey('fotos'), isFalse);
    expect((put['body'] as Map)['diagnosticItems'], [
      {'name': 'Ferrugem', 'nivel': 'LEVE', 'libraryItemId': 12},
    ]);
    expect((await payload(entries.last))['path'], '/visits/90/photos');
  });

  test('tirar uma foto manda a lista das que ficam', () async {
    await stack.local.seed(
      'visits',
      _visitJson(id: 90, fotos: ['fotos/a.jpg', 'fotos/b.jpg']),
      parentEntity: 'fields',
      parentId: 3,
    );

    await stack.repository().update(
      90,
      title: 'T',
      diagnostico: 'D',
      atividades: 'A',
      proximasEtapas: 'P',
      items: const [],
      keptPhotoKeys: const ['fotos/b.jpg'],
    );

    final put = await payload((await stack.local.outbox()).single);
    expect((put['body'] as Map)['fotos'], ['fotos/b.jpg']);
    expect(
      Visit.fromJson((await stack.local.data.byId('visits', 90))!).photoKeys,
      ['fotos/b.jpg'],
    );
  });

  test('excluir visita que nunca subiu apaga o registro, os pedidos e as fotos do aparelho', () async {
    final original = photo('a.jpg');
    final id = (await create(photos: [original.path])).id;
    final copy = File(
      (await payload((await stack.local.outbox()).last))['filePath'] as String,
    );
    expect(copy.existsSync(), isTrue);

    await stack.repository().delete(id);

    expect(await stack.local.data.all('visits'), isEmpty);
    expect(await stack.local.outbox(), isEmpty);
    expect(copy.existsSync(), isFalse);
    await stack.upload();
    expect(stack.backend.requests, isEmpty);
  });

  test(
    'excluir visita enviada pede DELETE e tira as fotos que esperavam',
    () async {
      await stack.local.seed(
        'visits',
        _visitJson(id: 90),
        parentEntity: 'fields',
        parentId: 3,
      );
      final original = photo('n.jpg');
      final repo = stack.repository();
      await repo.update(
        90,
        title: 'T',
        diagnostico: 'D',
        atividades: 'A',
        proximasEtapas: 'P',
        items: const [],
        keptPhotoKeys: const [],
        newPhotoPaths: [original.path],
      );

      await repo.delete(90);

      final entries = await stack.local.outbox();
      expect(entries.map((e) => e.kind), [
        OutboxKinds.update,
        OutboxKinds.delete,
      ]);
      expect(await stack.local.data.byId('visits', 90), isNull);
    },
  );
}

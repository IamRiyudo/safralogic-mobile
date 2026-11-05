import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';

import 'support/fake_backend.dart';
import 'support/visit_support.dart';

void main() {
  late VisitStack stack;
  late Directory source;

  Future<void> start([OfflineCoordinator? coordinator]) async {
    stack = VisitStack(
      coordinator: coordinator,
      handler: (r) {
        if (r.method == 'POST' && r.path.endsWith('/visits')) {
          return FakeReply(201, {
            'id': 55,
            'fieldId': 3,
            'title': 'Vistoria',
            'date': '2026-11-03',
            'status': 'OPEN',
          });
        }
        return FakeReply(200, {
          'id': 55,
          'fieldId': 3,
          'title': 'Vistoria',
          'date': '2026-11-03',
          'status': 'FINALIZED',
        });
      },
    );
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
    await stack.pending.start();
  }

  Future<void> flush() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  Future<Visit> newVisit({int photos = 0}) {
    final paths = [
      for (var i = 0; i < photos; i++)
        (File('${source.path}/$i.jpg')..writeAsBytesSync([i])).path,
    ];
    return stack.repository().create(
      fieldId: 3,
      title: 'Vistoria',
      date: DateTime(2026, 11, 3),
      clientRequestId: 'k',
      photoPaths: paths,
    );
  }

  test(
    'visita nova com fotos é uma linha só, com a contagem de fotos',
    () async {
      final coordinator = OfflineCoordinator();
      await start(coordinator);
      await newVisit(photos: 2);
      await flush();

      expect(stack.pending.all, hasLength(1));
      final item = stack.pending.all.single;
      expect(item.isVisitUpload, isTrue);
      expect(item.photoCount, 2);
      expect(item.statusLabel, 'Aguardando envio');
      expect(item.data['title'], 'Vistoria');
    },
  );

  test(
    'o que só espera a vez do motor, com sinal, não aparece na lista',
    () async {
      await start();
      await newVisit();
      await flush();

      expect(stack.pending.all, hasLength(1));
      expect(stack.pending.items, isEmpty);
    },
  );

  test('sem sinal a lista mostra o que espera', () async {
    await start(OfflineCoordinator());
    await newVisit();
    await flush();

    expect(stack.pending.items, hasLength(1));
    expect(stack.pending.waitingVisitsOf(3), 1);
  });

  test('pedido parado mostra o motivo; tentar de novo mantém a chave e volta para a fila', () async {
    await start();
    final visit = await newVisit();
    final entry = (await stack.local.outbox()).single;
    await (stack.local.db.update(stack.local.db.outboxEntries)).write(
      const OutboxEntriesCompanion(
        state: Value(OutboxStates.blocked),
        lastError: Value('Talhão sem ciclo ativo'),
      ),
    );
    await flush();

    final item = stack.pending.items.single;
    expect(item.stopped, isTrue);
    expect(item.error, 'Talhão sem ciclo ativo');
    expect(item.statusLabel, 'Envio parado');
    expect(item.ids, contains(visit.id));

    await stack.pending.retry(item);
    await flush();

    final again = (await stack.local.outbox()).single;
    expect(again.state, OutboxStates.pending);
    expect(again.lastError, isNull);
    final body = (jsonDecode(again.payloadJson) as Map)['body'] as Map;
    expect(body['clientRequestId'], 'k', reason: 'trocar duplicaria o que o servidor pode já ter criado');
    expect(again.seq, entry.seq);
  });

  test(
    'descartar visita nova apaga o registro, os pedidos e as fotos',
    () async {
      await start(OfflineCoordinator());
      await newVisit(photos: 1);
      final photo = File(
        (jsonDecode((await stack.local.outbox()).last.payloadJson)
                as Map)['filePath']
            as String,
      );
      await flush();

      await stack.pending.discard(stack.pending.all.single);
      await flush();

      expect(await stack.local.data.all('visits'), isEmpty);
      expect(await stack.local.outbox(), isEmpty);
      expect(photo.existsSync(), isFalse);
      expect(stack.pending.all, isEmpty);
    },
  );

  test('descartar a finalização devolve a visita para em aberto', () async {
    await start(OfflineCoordinator());
    await stack.local.seed(
      'visits',
      {
        'id': 90,
        'fieldId': 3,
        'title': 'V',
        'date': '2026-11-03',
        'status': 'OPEN',
      },
      parentEntity: 'fields',
      parentId: 3,
    );
    await stack.repository().finalize(90);
    await flush();
    expect(
      Visit.fromJson((await stack.local.data.byId('visits', 90))!).open,
      isFalse,
    );

    await stack.pending.discard(stack.pending.all.single);

    expect(
      Visit.fromJson((await stack.local.data.byId('visits', 90))!).open,
      isTrue,
    );
    expect(await stack.local.outbox(), isEmpty);
  });

  test('descartar a exclusão devolve a visita à lista', () async {
    await start(OfflineCoordinator());
    await stack.local.seed(
      'visits',
      {
        'id': 90,
        'fieldId': 3,
        'title': 'V',
        'date': '2026-11-03',
        'status': 'OPEN',
      },
      parentEntity: 'fields',
      parentId: 3,
    );
    await stack.repository().delete(90);
    await flush();
    expect(await stack.local.data.byId('visits', 90), isNull);

    await stack.pending.discard(stack.pending.all.single);

    expect(await stack.local.data.byId('visits', 90), isNotNull);
  });

  test(
    'o que esperou e subiu vira um aviso só; o que a pessoa descartou, nenhum',
    () async {
      await start(OfflineCoordinator());
      await newVisit();
      await newVisit();
      await flush();
      expect(stack.pending.items, hasLength(2));

      await stack.pending.discard(stack.pending.items.first);
      await stack.upload();
      await flush();

      expect(stack.pending.notices.take(), ['Vistoria']);
      expect(stack.pending.all, isEmpty);
    },
  );

  test('enviar na hora, com sinal, não vira aviso', () async {
    await start();
    await newVisit();
    await stack.upload();
    await flush();

    expect(stack.pending.notices.take(), isEmpty);
  });

  test('sair apagando: os arquivos que esperam envio são apagados', () async {
    await start(OfflineCoordinator());
    await newVisit(photos: 2);
    final photos = [
      for (final e in (await stack.local.outbox()).where(
        (e) => e.kind == OutboxKinds.photo,
      ))
        File((jsonDecode(e.payloadJson) as Map)['filePath'] as String),
    ];
    expect(photos.every((f) => f.existsSync()), isTrue);

    await stack.pending.deleteUnsentFiles();

    expect(photos.any((f) => f.existsSync()), isFalse);
  });
}

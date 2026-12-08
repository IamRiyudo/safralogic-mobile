import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/storage/json_store.dart';
import 'package:safralogic_mobile/features/assistant/assistant_controller.dart';
import 'package:safralogic_mobile/features/assistant/assistant_models.dart';
import 'package:safralogic_mobile/features/assistant/assistant_service.dart';
import 'package:safralogic_mobile/features/assistant/attachment.dart';
import 'package:safralogic_mobile/features/assistant/sse_parser.dart';

import 'support/fake_stream_backend.dart';

void main() {
  late FakeStreamBackend backend;
  late AssistantController chat;

  setUp(() async {
    backend = FakeStreamBackend();
    final api = await buildFakeApi(backend);
    chat = AssistantController(
      service: AssistantService(api.dio),
      userId: 'u-1',
    );
  });

  tearDown(() => chat.dispose());

  /// Deixa o controller consumir o que o backend falso já entregou.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  /// Espera a condição ficar verdadeira (até 5 s), em vez de um tempo fixo:
  /// com a máquina carregada, 20 ms não bastam para o pedido chegar.
  Future<void> until(FutureOr<bool> Function() condition) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!await condition()) {
      if (DateTime.now().isAfter(deadline)) {
        fail('condição não ficou verdadeira em 5 s');
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  /// O pedido de número [count] chegou ao backend falso.
  Future<void> untilRequests(int count) =>
      until(() => backend.requests.length >= count);

  test(
    'manda corpo no contrato do backend, pede stream e junta a resposta',
    () async {
      final done = chat.send('Calcule a calagem');
      await untilRequests(1);

      final req = backend.requests.single.options;
      expect(req.path, '/ai/stream');
      expect(req.method, 'POST');
      expect(req.responseType, ResponseType.stream);
      expect(req.headers['Accept'], 'text/event-stream');
      expect(backend.requests.single.body, {
        'message': 'Calcule a calagem',
        'fileBase64': null,
        'mimeType': null,
      });
      expect(req.receiveTimeout, assistantIdleTimeout);

      backend.sendEvent({'event': 'thinking'});
      backend.sendEvent({'event': 'tool_start', 'tool': 'calcular_gessagem'});
      backend.sendEvent({'delta': 'Aplique '});
      backend.sendEvent({'delta': '**2 t/ha**'});
      backend.sendEvent({'event': 'tool_done', 'tool': 'calcular_gessagem'});
      backend.sendEvent({'event': 'done'});
      await backend.finish();
      await done;

      expect(chat.sending, isFalse);
      expect(chat.failure, isNull);
      final answer = chat.messages.last;
      expect(answer.role, ChatRole.assistant);
      expect(answer.text, 'Aplique **2 t/ha**');
      expect(answer.tools.single.state, ToolState.done);
      expect(chat.messages.first.text, 'Calcule a calagem');
    },
  );

  test('não envia pergunta vazia nem uma segunda enquanto responde', () async {
    await chat.send('   ');
    expect(backend.requests, isEmpty);

    final first = chat.send('um');
    await untilRequests(1);
    await chat.send('dois');
    expect(backend.requests.length, 1);
    await backend.finish();
    await first;
  });

  test('anexo vai em base64 com o tipo do arquivo', () async {
    final attachment = buildAttachment(
      'solo.pdf',
      Uint8List.fromList([1, 2, 3]),
    );
    final done = chat.send('', attachment: attachment);
    await untilRequests(1);
    expect(backend.requests.single.body['fileBase64'], 'AQID');
    expect(backend.requests.single.body['mimeType'], 'application/pdf');
    expect(chat.messages.first.attachmentName, 'solo.pdf');
    await backend.finish();
    await done;
  });

  test('sem sinal: falha "offline", sem texto cru, e "tentar de novo" refaz a pergunta', () async {
    backend.failWith = DioExceptionType.connectionError;
    await chat.send('oi');
    expect(chat.failure, AssistantFailure.offline);
    expect(chat.messages.last.error, contains('precisa de conexão'));

    backend.failWith = null;
    final retry = chat.retry();
    await untilRequests(2);
    expect(backend.requests.length, 2);
    backend.sendEvent({'delta': 'voltei'});
    await backend.finish();
    await retry;

    expect(chat.failure, isNull);
    expect(
      chat.messages.length,
      2,
      reason: 'o par que falhou foi substituído, não empilhado',
    );
    expect(chat.messages.last.text, 'voltei');
  });

  test('429 e 413 e 500 viram mensagens próprias', () async {
    Future<AssistantFailure?> run(int status) async {
      backend.status = status;
      final c = AssistantController(
        service: AssistantService((await buildFakeApi(backend)).dio),
        userId: 'u',
      );
      addTearDown(c.dispose);
      await c.send('x');
      return c.failure;
    }

    expect(await run(429), AssistantFailure.rateLimited);
    expect(await run(413), AssistantFailure.tooLarge);
    expect(await run(500), AssistantFailure.server);
  });

  test(
    'parar no meio mantém o que já chegou e marca como interrompida',
    () async {
      final done = chat.send('longa');
      await untilRequests(1);
      backend.sendEvent({'delta': 'parte 1'});
      await settle();
      chat.cancel();
      await done;

      expect(chat.sending, isFalse);
      expect(chat.failure, isNull);
      expect(chat.messages.last.text, 'parte 1');
      expect(chat.messages.last.interrupted, isTrue);
    },
  );

  test(
    'silêncio do servidor (timeout de leitura) avisa que demorou demais',
    () async {
      final done = chat.send('x');
      await untilRequests(1);
      backend.sendEvent({'delta': 'começo'});
      backend.failStream(
        DioException(
          requestOptions: RequestOptions(path: '/ai/stream'),
          type: DioExceptionType.receiveTimeout,
        ),
      );
      await done;

      expect(chat.failure, AssistantFailure.timeout);
      expect(chat.messages.last.text, 'começo');
      expect(chat.messages.last.error, contains('demorou demais'));
    },
  );

  test('histórico: grava, lê de volta no mesmo usuário, corta em 60 e separa por usuário', () async {
    final dir = await Directory.systemTemp.createTemp('assistant_hist');
    addTearDown(() => dir.delete(recursive: true));
    final store = JsonStore(() async => dir);
    final api = await buildFakeApi(backend);

    AssistantController make(String user) => AssistantController(
      service: AssistantService(api.dio),
      userId: user,
      store: store,
    );

    final a = make('ana');
    addTearDown(a.dispose);
    for (var i = 0; i < 31; i++) {
      final done = a.send('pergunta $i');
      await untilRequests(i + 1);
      backend.sendEvent({'delta': 'resposta $i'});
      await backend.finish();
      await done;
    }

    final again = make('ana');
    addTearDown(again.dispose);
    // A gravação em disco é assíncrona: espera o histórico cortado aparecer.
    await until(() async {
      await again.load();
      return again.messages.length == assistantHistoryLimit &&
          again.messages.last.text == 'resposta 30';
    });
    expect(again.messages.length, assistantHistoryLimit);
    expect(again.messages.last.text, 'resposta 30');

    final other = make('beto');
    addTearDown(other.dispose);
    await other.load();
    expect(other.messages, isEmpty);

    await again.clear();
    final cleared = make('ana');
    addTearDown(cleared.dispose);
    await cleared.load();
    expect(cleared.messages, isEmpty);
  });

  test('fechar a tela cancela a chamada em andamento', () async {
    final own = AssistantController(
      service: AssistantService((await buildFakeApi(backend)).dio),
      userId: 'u-2',
    );
    final done = own.send('x');
    await untilRequests(1);
    own.dispose();
    await done.timeout(const Duration(seconds: 2));
    expect(backend.requests.length, 1);
  });

  group('cartão de Confirmar', () {
    Map<String, Object?> pending({
      String id = 'p1',
      String type = 'UPDATE',
      DateTime? expiresAt,
    }) => {
      'event': 'pending_action',
      'id': id,
      'type': type,
      'summary': ['Nome: Ana → Bia'],
      'link': '/fazendas/12',
      'expiresAt':
          (expiresAt ?? DateTime.now().add(const Duration(minutes: 10)))
              .toUtc()
              .toIso8601String(),
    };

    Map<String, Object?> outcome(
      String status, {
      String message = 'Feito.',
      String? undo,
    }) => {
      'status': status,
      'message': message,
      'link': '/fazendas/12',
      'undoActionId': undo,
    };

    /// Faz uma pergunta e deixa a proposta chegar; devolve o id da resposta.
    Future<String> propose({Map<String, Object?>? event}) async {
      final done = chat.send('Mude o nome da fazenda');
      await untilRequests(backend.requests.length + 1);
      backend.sendEvent({'delta': 'Confira antes de salvar.'});
      backend.sendEvent(event ?? pending());
      await backend.finish();
      await done;
      return chat.messages.last.id;
    }

    ActionCard cardOf(String id) =>
        chat.messages.firstWhere((m) => m.id == id).action!;

    test(
      'a proposta fica presa à resposta em que chegou, esperando o clique',
      () async {
        final id = await propose();
        final card = cardOf(id);
        expect(card.state, PendingActionState.waiting);
        expect(card.action.id, 'p1');
        expect(card.action.summary, ['Nome: Ana → Bia']);
        expect(chat.messages.last.text, 'Confira antes de salvar.');
        expect(
          backend.actionRequests,
          isEmpty,
          reason: 'nada vai ao servidor sem o clique',
        );
      },
    );

    test('confirmar manda só o id, trava enquanto envia e termina salvo com a volta', () async {
      final id = await propose();
      backend.actionGate = Completer<void>();
      backend.actionReplies.add((
        200,
        outcome('SAVED', message: 'Fazenda atualizada.', undo: 'u9'),
      ));

      final first = chat.decide(id, ActionDecision.confirm);
      await until(() => backend.actionRequests.isNotEmpty);
      expect(cardOf(id).state, PendingActionState.sending);
      expect(cardOf(id).deciding, ActionDecision.confirm);

      // Um segundo toque durante o envio não confirma duas vezes.
      await chat.decide(id, ActionDecision.confirm);
      await chat.decide(id, ActionDecision.cancel);
      backend.actionGate!.complete();
      await first;

      expect(backend.actionRequests.length, 1);
      final request = backend.actionRequests.single;
      expect(request.path, '/ai/actions/p1/confirm');
      expect(request.method, 'POST');
      expect(
        request.data,
        isNull,
        reason: 'o servidor já guarda o que será gravado',
      );
      final card = cardOf(id);
      expect(card.state, PendingActionState.saved);
      expect(card.message, 'Fazenda atualizada.');
      expect(card.undoId, 'u9');
    });

    test('descartar chama /cancel e nada fica salvo', () async {
      final id = await propose();
      backend.actionReplies.add((
        200,
        outcome('CANCELLED', message: 'Nada foi gravado.'),
      ));
      await chat.decide(id, ActionDecision.cancel);
      expect(backend.actionRequests.single.path, '/ai/actions/p1/cancel');
      expect(cardOf(id).state, PendingActionState.cancelled);
      expect(cardOf(id).undoId, isNull);
    });

    test('desfazer usa o id da volta e o cartão passa a "desfeito"', () async {
      final id = await propose();
      backend.actionReplies
        ..add((200, outcome('SAVED', undo: 'u9')))
        ..add((200, outcome('UNDONE', message: 'Voltou ao que era.')));
      await chat.decide(id, ActionDecision.confirm);
      await chat.decide(id, ActionDecision.undo);

      expect(backend.actionRequests.last.path, '/ai/actions/u9/undo');
      expect(cardOf(id).state, PendingActionState.undone);
      expect(cardOf(id).undoId, isNull);
    });

    test('desfazer só vale depois de salvar', () async {
      final id = await propose();
      await chat.decide(id, ActionDecision.undo);
      expect(backend.actionRequests, isEmpty);
      expect(cardOf(id).state, PendingActionState.waiting);
    });

    test(
      'o sistema recusou (FAILED): "não salvou" com o motivo em português',
      () async {
        final id = await propose();
        backend.actionReplies.add((
          200,
          outcome('FAILED', message: 'A fazenda já existe.'),
        ));
        await chat.decide(id, ActionDecision.confirm);
        expect(cardOf(id).state, PendingActionState.failed);
        expect(cardOf(id).message, 'A fazenda já existe.');
      },
    );

    test(
      '404 (venceu, já usada, de outra pessoa) vira "venceu" sem texto cru',
      () async {
        final id = await propose();
        backend.actionReplies.add((
          404,
          {'message': 'PendingActionNotFoundException: p1'},
        ));
        await chat.decide(id, ActionDecision.confirm);
        expect(cardOf(id).state, PendingActionState.expired);
        expect(
          cardOf(id).message,
          'Este pedido venceu ou já foi usado. Peça de novo ao assistente.',
        );
      },
    );

    test(
      'sem sinal: volta a esperar com a mensagem, e tentar de novo funciona',
      () async {
        final id = await propose();
        await chat.decide(
          id,
          ActionDecision.confirm,
        ); // fila vazia = sem conexão
        var card = cardOf(id);
        expect(card.state, PendingActionState.waiting);
        expect(
          card.message,
          'Não foi possível falar com o sistema. Verifique sua conexão e tente de novo.',
        );

        backend.actionReplies.add((200, outcome('SAVED')));
        await chat.decide(id, ActionDecision.confirm);
        card = cardOf(id);
        expect(card.state, PendingActionState.saved);
        expect(backend.actionRequests.length, 2);
      },
    );

    test(
      'desfazer sem sinal: continua salvo e o Desfazer segue disponível',
      () async {
        final id = await propose();
        backend.actionReplies.add((200, outcome('SAVED', undo: 'u9')));
        await chat.decide(id, ActionDecision.confirm);
        await chat.decide(id, ActionDecision.undo); // sem resposta na fila
        final card = cardOf(id);
        expect(card.state, PendingActionState.saved);
        expect(card.undoId, 'u9');
        expect(card.message, isNotNull);
      },
    );

    test('desfazer recusado ou vencido: segue salvo, com o motivo, sem novo Desfazer', () async {
      final id = await propose();
      backend.actionReplies
        ..add((200, outcome('SAVED', undo: 'u9')))
        ..add((404, {}));
      await chat.decide(id, ActionDecision.confirm);
      await chat.decide(id, ActionDecision.undo);
      final card = cardOf(id);
      expect(
        card.state,
        PendingActionState.saved,
        reason: 'o registro já está gravado',
      );
      expect(card.undoId, isNull);
      expect(card.message, contains('venceu'));
    });

    test(
      'uma proposta nova substitui a anterior e tira o Desfazer antigo',
      () async {
        final first = await propose();
        backend.actionReplies.add((200, outcome('SAVED', undo: 'u9')));
        await chat.decide(first, ActionDecision.confirm);
        final second = await propose(event: pending(id: 'p2'));
        expect(
          cardOf(first).undoId,
          isNull,
          reason: 'o servidor guarda uma ação por pessoa',
        );

        final third = await propose(event: pending(id: 'p3'));
        expect(cardOf(second).state, PendingActionState.superseded);
        expect(cardOf(third).state, PendingActionState.waiting);
      },
    );

    test(
      'confirmar depois do prazo não vai ao servidor: o cartão vence',
      () async {
        final late = AssistantController(
          service: AssistantService((await buildFakeApi(backend)).dio),
          userId: 'u-late',
          clock: () => DateTime.now().add(const Duration(minutes: 11)),
        );
        addTearDown(late.dispose);
        final done = late.send('x');
        await untilRequests(backend.requests.length + 1);
        backend.sendEvent(pending());
        await backend.finish();
        await done;
        await late.decide(late.messages.last.id, ActionDecision.confirm);
        expect(backend.actionRequests, isEmpty);
        expect(late.messages.last.action!.state, PendingActionState.expired);
      },
    );

    test('expireAction vence o cartão que ainda espera, e só ele', () async {
      final id = await propose();
      chat.expireAction(id);
      expect(cardOf(id).state, PendingActionState.expired);

      final other = await propose(event: pending(id: 'p2'));
      backend.actionReplies.add((200, outcome('SAVED', undo: 'u')));
      await chat.decide(other, ActionDecision.confirm);
      chat.expireAction(other);
      expect(cardOf(other).state, PendingActionState.saved);
    });

    test('o histórico guarda o cartão; o que esperava e já passou do prazo volta vencido', () async {
      final dir = await Directory.systemTemp.createTemp('assistant_card');
      addTearDown(() => dir.delete(recursive: true));
      final store = JsonStore(() async => dir);
      final api = await buildFakeApi(backend);
      final a = AssistantController(
        service: AssistantService(api.dio),
        userId: 'ana',
        store: store,
      );
      addTearDown(a.dispose);
      final done = a.send('x');
      await untilRequests(backend.requests.length + 1);
      backend.sendEvent(
        pending(expiresAt: DateTime.now().add(const Duration(minutes: 5))),
      );
      backend.sendEvent({
        'event': 'choices',
        'items': [
          {'label': 'A', 'value': 'a', 'detail': 'd'},
        ],
      });
      await backend.finish();
      await done;

      AssistantController again(DateTime at) => AssistantController(
        service: AssistantService(api.dio),
        userId: 'ana',
        store: store,
        clock: () => at,
      );
      final soon = again(DateTime.now());
      addTearDown(soon.dispose);
      await until(() async {
        await soon.load();
        return soon.messages.isNotEmpty && soon.messages.last.action != null;
      });
      expect(soon.messages.last.action!.state, PendingActionState.waiting);
      expect(soon.messages.last.choices.single.detail, 'd');

      final later = again(DateTime.now().add(const Duration(hours: 1)));
      addTearDown(later.dispose);
      await later.load();
      expect(later.messages.last.action!.state, PendingActionState.expired);
    });
  });

  group('botões de escolha', () {
    Future<void> offer(List<Map<String, String>> items) async {
      final done = chat.send('Conclua a pulverização do Talhão');
      await untilRequests(backend.requests.length + 1);
      backend.sendEvent({'delta': 'Qual deles?'});
      backend.sendEvent({'event': 'choices', 'items': items});
      await backend.finish();
      await done;
    }

    test(
      'as opções ficam presas à resposta, com o texto como pergunta',
      () async {
        await offer([
          {
            'label': 'Talhão 01',
            'value': 'Conclua a pulverização do Talhão 01',
            'detail': 'Soja',
          },
          {
            'label': 'Talhão 02',
            'value': 'Conclua a pulverização do Talhão 02',
          },
        ]);
        final answer = chat.messages.last;
        expect(answer.text, 'Qual deles?');
        expect(answer.choices.map((c) => c.label), ['Talhão 01', 'Talhão 02']);
        expect(chat.choicesStateAt(1), ChoicesState.open);
      },
    );

    test(
      'tocar numa opção envia o valor inteiro como a próxima pergunta',
      () async {
        await offer([
          {
            'label': 'Talhão 01',
            'value': 'Conclua a pulverização do Talhão 01',
          },
        ]);
        final next = chat.send(chat.messages.last.choices.single.value);
        await untilRequests(2);
        expect(
          backend.requests.last.body['message'],
          'Conclua a pulverização do Talhão 01',
        );
        expect(chat.choicesStateAt(1), ChoicesState.sending);
        backend.sendEvent({'delta': 'Concluída.'});
        await backend.finish();
        await next;
        expect(chat.choicesStateAt(1), ChoicesState.closed);
      },
    );

    // A caixa diz "Ou responda com o número": o número digitado vale o toque.
    test(
      'responder só com o número envia o valor da opção, como o toque',
      () async {
        await offer([
          {'label': 'Talhão 01', 'value': 'Liste as operações do "Talhão 01"'},
          {'label': 'Talhão 02', 'value': 'Liste as operações do "Talhão 02"'},
        ]);
        final next = chat.send(' 2. ');
        await untilRequests(2);
        expect(
          backend.requests.last.body['message'],
          'Liste as operações do "Talhão 02"',
        );
        expect(
          chat.messages[chat.messages.length - 2].text,
          'Liste as operações do "Talhão 02"',
        );
        backend.sendEvent({'delta': 'Nenhuma operação.'});
        await backend.finish();
        await next;
      },
    );

    test('número fora das opções vai como foi digitado', () async {
      await offer([
        {'label': 'Talhão 01', 'value': 'Liste as operações do "Talhão 01"'},
      ]);
      final next = chat.send('7');
      await untilRequests(2);
      expect(backend.requests.last.body['message'], '7');
      await backend.finish();
      await next;
    });

    test('número sem caixa de opções aberta vai como foi digitado', () async {
      await offer([
        {'label': 'Talhão 01', 'value': 'Liste as operações do "Talhão 01"'},
      ]);
      final first = chat.send('obrigado');
      await untilRequests(2);
      backend.sendEvent({'delta': 'De nada.'});
      await backend.finish();
      await first;

      final next = chat.send('1');
      await untilRequests(3);
      expect(backend.requests.last.body['message'], '1');
      await backend.finish();
      await next;
    });

    test('se o envio da escolha falha antes de trazer conteúdo, dá para escolher de novo', () async {
      await offer([
        {'label': 'A', 'value': 'a'},
      ]);
      backend.failWith = DioExceptionType.connectionError;
      await chat.send('a');
      expect(chat.choicesStateAt(1), ChoicesState.failed);
    });
  });

  group('anexo', () {
    test('aceita só os tipos do backend e o limite de 10 MB', () {
      expect(buildAttachment('F.PNG', Uint8List(4)).mimeType, 'image/png');
      expect(buildAttachment('a.csv', Uint8List(4)).mimeType, 'text/csv');
      expect(
        () => buildAttachment('a.exe', Uint8List(4)),
        throwsA(isA<AttachmentException>()),
      );
      expect(
        () => buildAttachment('a', Uint8List(4)),
        throwsA(isA<AttachmentException>()),
      );
      expect(
        () => buildAttachment('a.pdf', Uint8List(0)),
        throwsA(isA<AttachmentException>()),
      );
      expect(
        () => buildAttachment('a.pdf', Uint8List(maxAttachmentBytes + 1)),
        throwsA(isA<AttachmentException>()),
      );
      expect(
        buildAttachment('a.pdf', Uint8List(maxAttachmentBytes)).name,
        'a.pdf',
      );
    });
  });
}

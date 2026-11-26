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
